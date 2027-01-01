// SPDX-License-Identifier: GPL-3.0-only
part of 'recall.dart';

class RecallStorage extends StatefulWidget {
  final int account;
  const RecallStorage(this.account, {super.key});
  @override
  State<RecallStorage> createState() => _StorageState();
}

class _StorageState extends State<RecallStorage> {
  List<Map> rows = [];
  Map<String, String> titles = {};
  int limit = 128;
  bool busy = true, failed = false;
  String t(String en, String es) => _label(context, en, es);

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh({String? method, Map changes = const {}}) async {
    setState(() { busy = true; failed = false; });
    final args = {'account': widget.account};
    try {
      if (method != null) await _bridge.invokeMethod<bool>(method, {...args, ...changes});
      final inventory = await _bridge.invokeListMethod<Map>('inventory', args) ?? [];
      final data = (await _bridge.invokeMapMethod('storage', args))!;
      titles = {for (final item in inventory) item['scope'] as String: item['title'] as String};
      rows = (data['rows'] as List).cast<Map>();
      limit = data['limit'] as int;
    } on PlatformException {
      failed = true;
      rows = [];
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String size(int n) => n < 1024 ? '$n B' : n < 1048576 ? '${(n/1024).toStringAsFixed(1)} KiB' : '${(n/1048576).toStringAsFixed(1)} MiB';

  Widget cache(Map row, String name, String kind) {
    final bytes = row[kind] as int;
    final label = kind == 'index' ? t('Index', 'Índice') : t('Thumbnails', 'Miniaturas');
    return ListTile(
      title: Text(label),
      subtitle: Text("${kind == 'index' ? '≈ ' : ''}${size(bytes)}"),
      trailing: IconButton(icon: const Icon(Icons.delete_outline), tooltip: t('Clear', 'Vaciar'),
        onPressed: busy || bytes == 0 ? null : () async {
          final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
            title: Text('$name · $label'),
            content: Text(kind == 'index'
              ? t('Clear local records and paused scans? Scan again to browse. Thumbnails are kept.',
                  '¿Borrar registros y análisis pausados? Tendrás que analizar de nuevo. Se conservan las miniaturas.')
              : t('Clear cached previews? The index and originals are kept.',
                  '¿Vaciar las miniaturas? Se conservan el índice y los originales.')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(t('Cancel', 'Cancelar'))),
              TextButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Clear', 'Vaciar'))),
            ],
          ));
          if (mounted && ok == true) await refresh(method: 'clearCache', changes: {'scope': row['scope'], 'kind': kind});
        }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hidden = t('Removed sources', 'Fuentes retiradas');
    return Scaffold(appBar: AppBar(title: Text(t('Cache management', 'Gestión de cachés'))),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(12), children: [
        if (busy) const LinearProgressIndicator(),
        if (failed) TextButton(onPressed: () => refresh(), child: Text(t('Retry', 'Reintentar'))),
        ListTile(title: Text(t('Thumbnail limit', 'Límite de miniaturas')),
          subtitle: Text(size(rows.fold<int>(0, (n, row) => n + (row['thumbs'] as int)))),
          trailing: DropdownButton<int>(value: limit,
            items: [for (final mb in [32,128,256,512]) DropdownMenuItem(value: mb, child: Text('$mb MiB'))],
            onChanged: busy ? null : (mb) => refresh(method: 'limit', changes: {'mb': mb}))),
        Text(t('Oldest unused previews are evicted first. Sizes exclude SQLite overhead and TDLib storage.',
          'Primero se descartan las miniaturas que llevan más tiempo sin usarse. Los tamaños excluyen el espacio interno de SQLite y TDLib.')),
        for (final row in rows)
          if (titles.containsKey(row['scope']) || (row['scope'] == '' && (row['thumbs'] != 0 || row['index'] != 0)))
            Card(child: Column(children: [
              ListTile(title: Text(titles[row['scope']] ?? hidden)),
              for (final kind in ['thumbs','index']) cache(row, titles[row['scope']] ?? hidden, kind),
            ])),
      ])));
  }
}

class RecallGallery extends StatefulWidget {
  const RecallGallery({super.key});
  @override
  State<RecallGallery> createState() => _GalleryState();
}

typedef _Photo = ({DateTime date, String scope, int id, bool video, AvesEntry? local});

class _GalleryState extends State<RecallGallery> with WidgetsBindingObserver {
  int account = 0, generation = 0;
  int columns = 4;
  bool loading = true, failed = false, combined = false;
  String scope = '', kind = 'all';
  List<Map> sources = [];
  List<_Photo> photos = [];
  String t(String en, String es) => _label(context, en, es);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    final run = ++generation;
    setState(() { loading = true; failed = false; photos = []; sources = []; });
    try {
      final status = await _bridge.invokeMapMethod('status', {});
      if (!mounted || run != generation) return;
      if (status?['state'] != 'ready') {
        account = 0;
        return;
      }
      account = status!['account'] as int;
      final args = {'account': account};
      final active = await _bridge.invokeListMethod<Map>('inventory', args) ?? [];
      final result = <_Photo>[];
      for (final source in active) {
        final key = source['scope'] as String;
        for (int offset = 0; mounted && run == generation; offset += 500) {
          final page = await _bridge.invokeListMethod<Map>('grid', {...args, 'scope': key, 'offset': offset}) ?? [];
          for (final row in page) {
            result.add((date: DateTime.fromMillisecondsSinceEpoch((row['date'] as int)*1000),
                scope: key, id: row['msg'] as int, video: row['kind'] == 'videos', local: null));
          }
          if (page.length < 500) break;
        }
      }
      if (!mounted || run != generation) return;
      if (!active.any((s) => s['scope'] == scope)) scope = '';
      if (combined) {
        for (final entry in context.read<CollectionSource>().visibleEntries) {
          if (entry.trashed) continue;
          result.add((date: entry.bestDate ?? DateTime(1970), scope: '', id: entry.id,
              video: entry.mimeType.startsWith('video/'), local: entry));
        }
      }
      result.sort((a,b) {
        final d = b.date.compareTo(a.date);
        return d == 0 ? b.id.compareTo(a.id) : d;
      });
      sources = active;
      photos = result;
    } on PlatformException {
      if (run == generation) failed = true;
    } finally {
      if (mounted && run == generation) setState(() => loading = false);
    }
  }

  Widget grid() {
    final rows = <List<_Photo>>[];
    final headers = <int>{};
    int month = -1;
    for (final photo in photos) {
      if (scope.isNotEmpty && photo.scope != scope) continue;
      if (kind != 'all' && photo.video != (kind == 'videos')) continue;
      final key = photo.date.year*12 + photo.date.month;
      if (month != key) {
        month = key;
        headers.add(rows.length);
        rows.add([]);
      } else if (rows.last.length == columns) {
        rows.add([]);
      }
      rows.last.add(photo);
    }
    if (rows.isEmpty) return Center(child: Text(t('No matches. Check Remote catalog.', 'Sin resultados. Revisa Catálogo remoto.')));
    return ListView.builder(key: ValueKey('$generation/$scope/$kind/$columns'),
      cacheExtent: 220, itemCount: rows.length, itemBuilder: (context, index) {
        final row = rows[index];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (headers.contains(index)) Padding(padding: const EdgeInsets.all(12),
            child: Text(MaterialLocalizations.of(context).formatMonthYear(row.first.date))),
          Row(children: [
            for (final photo in row) Expanded(child: Padding(padding: const EdgeInsets.all(1),
              child: AspectRatio(aspectRatio: 1, child: _Preview(account, photo)))),
            if (row.length < columns) Spacer(flex: columns-row.length),
          ]),
        ]);
      });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Telegram'), actions: [
      IconButton(icon: const Icon(Icons.grid_view), tooltip: t('Columns', 'Columnas'),
        onPressed: () => setState(() => columns = columns == 4 ? 6 : columns == 6 ? 3 : 4)),
      IconButton(icon: const Icon(Icons.refresh), tooltip: t('Reload', 'Recargar'), onPressed: loading ? null : load),
    ]),
    body: SafeArea(child: loading ? const Center(child: CircularProgressIndicator())
      : failed ? Center(child: TextButton(onPressed: load, child: Text(t('Retry', 'Reintentar'))))
      : account == 0 ? Center(child: TextButton(onPressed: () async {
          await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const _TelegramPage()));
          if (mounted) load();
        }, child: Text(t('Connect Telegram', 'Conectar Telegram'))))
      : Column(children: [
        Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
            child: DropdownButton<String>(isExpanded: true, value: scope,
              items: [
                DropdownMenuItem(value: '', child: Text(combined ? t('Combined', 'Combinada') : t('Telegram only', 'Solo Telegram'))),
                for (final source in sources) DropdownMenuItem(value: source['scope'] as String,
                  child: Text(source['title'] as String, overflow: TextOverflow.ellipsis)),
              ], onChanged: (v) => setState(() => scope = v ?? '')))),
          IconButton(icon: const Icon(Icons.folder_open), tooltip: t('Remote catalog', 'Catálogo remoto'),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _Catalog(account)));
              if (mounted) load();
            }),
        ]),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(spacing: 6, children: [
          for (final filter in {'all': t('All', 'Todo'), 'photos': t('Photos', 'Fotos'), 'videos': t('Videos', 'Vídeos')}.entries)
            ChoiceChip(label: Text(filter.value), selected: kind == filter.key, onSelected: (_) => setState(() => kind = filter.key)),
          FilterChip(label: Text(t('Include local', 'Incluir locales')), selected: combined && scope.isEmpty,
            onSelected: (v) { combined = v; scope = ''; load(); }),
        ])),
        Expanded(child: grid()),
      ])));
}

// Limit live requests across routes. Disposed cells never start queued downloads.
class _Preview extends StatefulWidget {
  final int account;
  final _Photo photo;
  const _Preview(this.account, this.photo);
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  static final waiting = <_PreviewState>[];
  static int running = 0;
  Timer? delay;
  ImageProvider? provider;

  @override
  void initState() {
    super.initState();
    final entry = widget.photo.local;
    if (entry != null) {
      provider = entry.getThumbnail(extent: 320);
    } else {
      schedule();
    }
  }

  void schedule() {
    delay = Timer(const Duration(milliseconds: 90), () {
      if (Scrollable.recommendDeferredLoadingForContext(context)) return schedule();
      waiting.add(this);
      pump();
    });
  }

  static void pump() {
    while (running < 2 && waiting.isNotEmpty) {
      final next = waiting.removeAt(0);
      running++;
      next.fetch().whenComplete(() { running--; pump(); });
    }
  }

  Future<void> fetch() async {
    final photo = widget.photo;
    try {
      final bytes = await _bridge.invokeMethod<Uint8List>('thumbnail', {
        'account': widget.account, 'scope': photo.scope, 'msg': photo.id,
      });
      if (mounted && bytes != null) setState(() => provider = MemoryImage(bytes));
    } on PlatformException {
      // A missing thumbnail must never cause an original download.
    }
  }

  @override
  void dispose() {
    delay?.cancel();
    waiting.remove(this);
    if (provider is MemoryImage) provider?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final image = provider;
    final fallback = Center(child: Icon(photo.video ? Icons.movie_outlined : Icons.image_outlined));
    return GestureDetector(
      onTap: image == null ? null : () => Navigator.push(context, MaterialPageRoute<void>(builder: (context) =>
        Scaffold(backgroundColor: Colors.black, appBar: AppBar(title: Text(_label(context,'Preview','Vista previa'))),
          body: Center(child: InteractiveViewer(child: Image(image: image, width: double.infinity, fit: BoxFit.contain,
            errorBuilder: (_,_,_) => fallback)))))),
      child: ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: Stack(fit: StackFit.expand, children: [
        if (image == null) fallback else Image(image: image, fit: BoxFit.cover, errorBuilder: (_,_,_) => fallback),
        if (photo.local == null || photo.video) Positioned(right: 3, bottom: 3, child: DecoratedBox(
          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
          child: Row(children: [
            if (photo.local == null) const Icon(Icons.cloud_outlined, color: Colors.white, size: 16),
            if (photo.video) const Icon(Icons.play_arrow, color: Colors.white, size: 16),
          ]))),
      ])));
  }
}
