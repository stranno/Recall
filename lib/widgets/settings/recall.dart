import 'package:aves/theme/colors.dart';
import 'package:aves/widgets/settings/common/tile_leading.dart';
import 'dart:ui' show FrameTiming;
import 'package:aves/model/source/collection_source.dart';
import 'package:aves/model/source/tag.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:aves/widgets/settings/settings_definition.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:aves/model/entry/entry.dart';
import 'package:aves/model/entry/extensions/images.dart';

part 'recall_gallery.dart';

const _bridge = MethodChannel('recall.app/settings');
String _label(BuildContext c, String en, String es) => Localizations.localeOf(c).languageCode == 'es' ? es : en;

class RecallSection extends SettingsSection {
  @override
  String get key => 'recall';
  @override
  Widget icon(BuildContext context) => SettingsTileLeading(
    icon: Icons.cloud_outlined,
    color: context.select<AvesColorsData, Color>((v) => v.recall),
  );
  @override
  String title(BuildContext context) => 'Recall';
  @override
  Future<List<SettingsTile>> tiles(BuildContext context) async => [_RecallTile(false), _RecallTile(true), _DiagnosticsTile()];
}

class _RecallTile extends SettingsTile {
  final bool update;
  _RecallTile(this.update);
  @override
  List<String> get settingKeys => [];
  @override
  String title(BuildContext context) => update ? _label(context, 'Updates', 'Actualizaciones') : 'Telegram';
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title(context)),
    leading: Icon(update ? Icons.system_update : Icons.send_outlined),
    onTap: () async {
      if (update) {
        await _bridge.invokeMethod<void>('updates');
      } else {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _TelegramPage()));
      }
    },
  );
}

class _TelegramPage extends StatefulWidget {
  const _TelegramPage();
  @override
  State<_TelegramPage> createState() => _TelegramState();
}

class _TelegramState extends State<_TelegramPage> {
  final field = TextEditingController();
  final hash = TextEditingController();
  Timer? timer;
  Map state = {};
  bool polling = false, busy = false;
  String? failure;
  String t(String en, String es) => _label(context, en, es);

  @override
  void initState() {
    super.initState();
    refresh('open');
    timer = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    field.dispose();
    hash.dispose();
    super.dispose();
  }

  static const labelsForInput = {'setup', 'phone', 'code', 'email', 'emailCode', 'password'};

  Future<void> refresh([String method = 'status']) async {
    final passive = method == 'status';
    if (busy || (passive && polling)) return;
    if (passive) {
      polling = true;
    } else {
      setState(() { busy = true; failure = null; });
    }
    try {
      final next = await _bridge.invokeMapMethod(method, {
        if (labelsForInput.contains(method)) 'text': method == 'password' ? field.text : field.text.trim(),
        if (method == 'setup') 'hash': hash.text.trim(),
      }).timeout(const Duration(seconds: 15));
      if (!mounted || next == null || (passive && busy)) return;
      if (next['state'] != state['state'] || !passive) {
        field.clear();
        hash.clear();
      }
      if (!passive || next['state'] != state['state'] || next['online'] != state['online'] ||
          next['error'] != state['error'] || next['state'] == 'qr') {
        setState(() => state = next);
      }
    } catch (e) {
      if (mounted) setState(() => failure = e is PlatformException && e.message != null
          ? e.message : t('Connection unavailable. Try again.', 'Conexión no disponible. Reinténtalo.'));
    } finally {
      if (passive) {
        polling = false;
      } else if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = state['state'] as String? ?? 'wait';
    final labels = {
      'setup':'API ID', 'phone':t('Phone with country code', 'Teléfono con prefijo internacional'),
      'code':t('Login code', 'Código de acceso'), 'password':t('Two-step password', 'Contraseña en dos pasos'),
      'email':t('Email', 'Correo electrónico'), 'emailCode':t('Email code', 'Código del correo'),
    };
    Widget action(String title, String method) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: OutlinedButton(onPressed: busy ? null : () {
        if (method == 'setup' && ((int.tryParse(field.text.trim()) ?? 0) <= 0 ||
            !RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(hash.text.trim()))) {
          setState(() => failure = t('Check API ID and hash', 'Revisa el API ID y el hash'));
          return;
        }
        refresh(method);
      }, child: Text(title)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Telegram')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        if (step == 'phone') ...[
          Text(t('Recall uses the Telegram API and opens a full cloud session. On this phone, sign in with your number. For QR, scan with Telegram on a second device.',
              'Recall usa la API de Telegram y abre una sesión completa. En este móvil, accede con tu número. Para usar el QR, escanéalo desde Telegram en otro dispositivo.')),
          const SizedBox(height: 12),
        ],
        if (step == 'setup') ...[
          Text(t('Optional connection through the Telegram API. This gives Recall a full cloud session. Register your own application at my.telegram.org/apps. Credentials stay on this device.',
              'Conexión opcional mediante la API de Telegram. Recall obtiene una sesión completa en la nube. Registra tu aplicación en my.telegram.org/apps. Las credenciales se guardan en este dispositivo.')),
          const SizedBox(height: 16),
        ],
        if (labels.containsKey(step)) ...[
          TextField(key: ValueKey(step), controller: field, obscureText: step == 'password',
            autocorrect: false, enableSuggestions: false,
            keyboardType: step == 'phone' ? TextInputType.phone : step == 'setup' ? TextInputType.number : TextInputType.text,
            decoration: InputDecoration(labelText: labels[step])),
          if (step == 'setup') TextField(controller: hash, obscureText: true, autocorrect: false,
            enableSuggestions: false, decoration: const InputDecoration(labelText: 'API hash')),
          action(step == 'phone' ? t('Sign in by phone', 'Acceder por teléfono') : t('Continue', 'Continuar'), step),
          if (step == 'phone') action(t('Sign in with QR', 'Acceder mediante QR'), 'qr'),
        ],
        if (step == 'qr') ...[
          Text(t('Scan in Telegram → Settings → Devices', 'Escanea en Telegram → Ajustes → Dispositivos')),
          Image.memory(state['qr'] as Uint8List, height: 260, gaplessPlayback: true),
        ],
        if (step == 'ready') ...[
          Text(state['online'] == true ? t('Connected', 'Conectado') : t('Reconnecting…', 'Reconectando…')),
          ListTile(title: Text(t('Groups, channels and topics', 'Grupos, canales y temas')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _Sources(state['account'] as int)))),
          ListTile(title: Text(t('Telegram gallery', 'Galería de Telegram')),
            leading: const Icon(Icons.cloud_outlined),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RecallGallery()))),
          ListTile(title: Text(t('Cache management', 'Gestión de cachés')),
            leading: const Icon(Icons.storage),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RecallStorage(state['account'] as int)))),
          ListTile(
            title: Text(t('Remote catalog', 'Catálogo remoto')),
            subtitle: Text(t('Scan selected sources', 'Analizar las fuentes seleccionadas')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _Catalog(state['account'] as int))),
          ),
        ],
        if (step == 'unsupported') Text(t('Register in the official Telegram app first.', 'Regístrate primero en la aplicación oficial de Telegram.')),
        if (busy || step == 'wait') const LinearProgressIndicator(),
        if (failure != null || state['error'] != null) Text(failure ?? state['error'].toString(), style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (failure != null && state.isEmpty) action(t('Retry', 'Reintentar'), 'open'),
        if (step == 'offline') action(t('Connect Telegram', 'Conectar Telegram'), 'open'),
        if (step != 'setup' && step != 'offline' && state.isNotEmpty) action(step == 'ready' ? t('Sign out', 'Cerrar sesión') : t('Cancel', 'Cancelar'), 'logout'),
      ]),
    );
  }
}

class _Sources extends StatefulWidget {
  final int account;
  const _Sources(this.account);
  @override
  State<_Sources> createState() => _SourceState();
}

class _SourceState extends State<_Sources> {
  final selected = <String>{};
  List<Map> rows = [];
  bool busy = true, archive = false;
  String? error;
  String query = '';
  String t(String en, String es) => _label(context, en, es);
  Map<String, dynamic> get args => {'account': widget.account};

  @override
  void initState() {
    super.initState();
    load(initial: true);
  }

  Future<void> load({bool initial = false}) async {
    setState(() { busy = true; error = null; });
    try {
      if (initial) selected.addAll(await _bridge.invokeListMethod<String>('selected', args) ?? []);
      final chats = await _bridge.invokeListMethod<Map>('chats', {...args, 'archive': archive, 'text': query});
      if (mounted) rows = chats ?? [];
    } on PlatformException catch (e) {
      error = e.message;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> topics(Map chat) async {
    setState(() { busy = true; error = null; });
    try {
      final list = await _bridge.invokeListMethod<Map>('topics', {...args, 'chat': chat['id']});
      if (!mounted) return;
      if (list == null || list.isEmpty) {
        error = t('No topics', 'Sin temas');
        return;
      }
      final prefix = "${chat['id']}/";
      await showDialog<void>(context: context, builder: (context) => StatefulBuilder(builder: (context, change) =>
        AlertDialog(title: Text(chat['title'] as String), content: SizedBox(width: 360, height: 360,
          child: ListView.builder(itemCount: list.length, itemBuilder: (_, i) {
            final topic = list[i];
            final key = "$prefix${topic['id']}";
            return CheckboxListTile(title: Text(topic['title'] as String), value: selected.contains(key),
              onChanged: (v) => change(() {
                selected.remove('${prefix}0');
                if (v == true) { selected.add(key); } else { selected.remove(key); }
              }));
          })), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))])));
    } on PlatformException catch (e) {
      error = e.message;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() => busy = true);
    try {
      final ok = await _bridge.invokeMethod<bool>('save', {...args, 'items': selected.toList()});
      if (mounted && ok == true) { Navigator.pop(context); return; }
      error = 'Save failed';
    } on PlatformException catch (e) {
      error = e.message;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Sources', 'Fuentes')), actions: [
      TextButton(onPressed: busy ? null : save, child: Text("${t('Save', 'Guardar')} (${selected.length})")),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TextField(
        enabled: !busy, decoration: InputDecoration(labelText: t('Search chats by name', 'Buscar chats por nombre')),
        onSubmitted: (s) { query = s; load(); })),
      Text(t('Removed sources stay hidden. Manage saved data in Cache management.',
        'Las fuentes retiradas se ocultan. Puedes borrar sus datos en Gestión de cachés.')),
      SwitchListTile(title: Text(t('Archive', 'Archivados')), value: archive,
        onChanged: busy || query.isNotEmpty ? null : (v) { archive = v; load(); }),
      if (busy) const LinearProgressIndicator(),
      if (error != null) TextButton(onPressed: busy ? null : () => load(), child: Text(error!)),
      Expanded(child: ListView.builder(itemCount: rows.length, itemBuilder: (_, i) {
        final chat = rows[i];
        final prefix = "${chat['id']}/";
        final all = '${prefix}0';
        final count = selected.where((s) => s.startsWith(prefix)).length;
        return CheckboxListTile(title: Text(chat['title'] as String),
          subtitle: Text(count > 0 && !selected.contains(all) ? "$count ${t('topics','temas')}" : "${chat['id']}"),
          secondary: chat['group'] == true ? IconButton(icon: const Icon(Icons.forum_outlined),
            tooltip: t('Topics', 'Temas'), onPressed: busy ? null : () => topics(chat)) : null,
          value: selected.contains(all), onChanged: busy ? null : (v) => setState(() {
            selected.removeWhere((s) => s.startsWith(prefix));
            if (v == true) selected.add(all);
          }));
      })),
    ]),
  );
}

// A short, opt-in measurement. No frame history or media identifiers leave memory.
class _DiagnosticsTile extends SettingsTile {
  static int frames = 0, slow = 0;
  static Timer? stop;
  static void measure(List<FrameTiming> timings) {
    for (final timing in timings) {
      frames++;
      if (timing.buildDuration.inMicroseconds > 16667 || timing.rasterDuration.inMicroseconds > 16667) slow++;
    }
  }

  static void start() {
    if (stop != null) return;
    frames = slow = 0;
    WidgetsBinding.instance.addTimingsCallback(measure);
    stop = Timer(const Duration(seconds: 30), () {
      WidgetsBinding.instance.removeTimingsCallback(measure);
      stop = null;
    });
  }

  @override
  List<String> get settingKeys => [];
  @override
  String title(BuildContext context) => _label(context, 'Local diagnostics', 'Diagnóstico local');
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title(context)), leading: const Icon(Icons.speed),
    onTap: () {
      final entries = context.read<CollectionSource>().allEntries;
      final pending = entries.where(TagMixin.catalogEntriesTest).length;
      final cache = PaintingBinding.instance.imageCache;
      String t(String en, String es) => _label(context, en, es);
      showDialog<void>(context: context, builder: (context) => AlertDialog(
        title: Text(title(context)),
        content: Text([
          "${t('Catalog pending', 'Por catalogar')}  $pending / ${entries.length}",
          "${t('Image cache', 'Caché de imágenes')}  ${cache.currentSizeBytes ~/ 1048576} MiB",
          "${t('Frames over 16.7 ms (build or raster)', 'Fotogramas de más de 16,7 ms (UI o rasterizado)')}  $slow / $frames",
          '',
          t('Start sampling, scroll for 30 seconds, then reopen this panel.', 'Inicia la medición, desplázate durante 30 segundos y vuelve a este panel.'),
        ].join('\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
          TextButton(onPressed: stop != null ? null : () { start(); Navigator.pop(context); }, child: Text(t('Measure', 'Medir'))),
        ],
      ));
    },
  );
}

class _Catalog extends StatefulWidget {
  final int account;
  const _Catalog(this.account);

  @override
  State<_Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<_Catalog> {
  List<Map> sources = [];
  List<Map> records = [];
  Map? current;
  bool loading = false, stop = false;
  String? scanning, error;
  int checked = 0, offset = 0;
  bool get busy => loading || scanning != null;
  String t(String en, String es) => _label(context, en, es);
  Map<String, dynamic> get args => {'account': widget.account};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({Map? source, int start = 0, bool clear = false}) async {
    setState(() { loading = true; error = null; });
    try {
      if (clear) await _bridge.invokeMethod<bool>('clearIndex', args);
      if (source == null) {
        sources = await _bridge.invokeListMethod<Map>('inventory', args) ?? [];
      } else {
        records = await _bridge.invokeListMethod<Map>('records', {...args, 'scope': source['scope'], 'offset': start}) ?? [];
      }
      current = source;
      offset = start;
    } on PlatformException catch (e) {
      error = e.message;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> scan(Map source, {bool restart = false, bool incremental = false}) async {
    if (busy) return;
    setState(() {
      error = null;
      scanning = source['scope'] as String;
      stop = false;
      checked = restart ? 0 : (source['checked'] as int? ?? 0);
    });
    String? failure;
    try {
      while (mounted && !stop) {
        final page = await _bridge.invokeMapMethod('scanPage', {...args, 'scope': scanning, 'restart': restart, 'incremental': incremental});
        if (!mounted) return;
        restart = false;
        setState(() => checked = page!['checked'] as int);
        if (page!['done'] == true) break;
      }
    } on PlatformException catch (e) {
      failure = e.message;
    } finally {
      if (mounted) {
        await load();
        if (mounted) setState(() { scanning = null; error ??= failure; });
      }
    }
  }

  Future<void> confirmClear() async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(t('Clear local catalog?', '¿Vaciar el catálogo local?')),
      content: Text(t('This clears the index and paused scans for this account. Telegram files stay untouched.',
        'Se borrarán el índice y los análisis pausados de esta cuenta. Se conservarán los archivos de Telegram.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Cancel', 'Cancelar'))),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Clear', 'Vaciar'))),
      ],
    ));
    if (mounted && confirmed == true) await load(clear: true);
  }

  String date(int millis) {
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    return MaterialLocalizations.of(context).formatMediumDate(d);
  }

  Widget sourceTile(Map source) {
    final paused = source['paused'] == true;
    final active = scanning == source['scope'];
    final synced = source['synced'] as int? ?? 0;
    final photos = source['photos'] ?? 0, videos = source['videos'] ?? 0;
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(source['title'] as String, style: Theme.of(context).textTheme.titleMedium),
        if (synced > 0) Text("$photos ${t('photos', 'fotos')} · $videos ${t('videos', 'vídeos')} · ${date(synced)}"),
        if (active || paused) Text("${active ? checked : source['checked']} ${t('messages checked', 'mensajes revisados')}"),
        Wrap(spacing: 8, children: [
          if (active)
            TextButton(onPressed: stop ? null : () => setState(() => stop = true), child: Text(t('Pause', 'Pausar')))
          else ...[
            TextButton(onPressed: busy ? null : () => scan(source),
              child: Text(paused ? t('Resume', 'Reanudar') : t('Scan', 'Analizar'))),
            if (synced > 0 && !paused) TextButton(onPressed: busy ? null : () => scan(source, incremental: true),
              child: Text(t('Update', 'Actualizar'))),
            if (paused) TextButton(onPressed: busy ? null : () => scan(source, restart: true), child: Text(t('Restart', 'Reiniciar'))),
            if (synced > 0) TextButton(onPressed: busy ? null : () => load(source: source), child: Text(t('Browse', 'Explorar'))),
          ],
        ]),
      ],
    )));
  }

  Widget recordTile(Map row) {
    final video = row['kind'] == 'videos';
    final capture = row['captured'] as int;
    final name = row['name'] as String;
    final bytes = row['bytes'] as int;
    return ListTile(
      leading: Icon(video ? Icons.movie_outlined : Icons.image_outlined),
      title: Text(name.isEmpty ? t('Photo', 'Foto') : name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text([
        capture > 0 ? t('Captured', 'Captura') : t('Sent', 'Envío'),
        date((capture > 0 ? capture : row['sent'] as int) * 1000),
        if (row['width'] != 0) "${row['width']} × ${row['height']}",
        if (bytes > 0) '${(bytes / 1048576).toStringAsFixed(2)} MiB',
      ].join(' · ')),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(current?['title'] as String? ?? t('Remote catalog', 'Catálogo remoto')),
      leading: current == null ? null : BackButton(onPressed: () => load()),
      actions: [
        if (current == null && sources.isNotEmpty)
          IconButton(onPressed: busy ? null : confirmClear, tooltip: t('Clear local index', 'Vaciar índice local'), icon: const Icon(Icons.delete_outline)),
      ],
    ),
    body: SafeArea(child: Column(children: [
      if (busy) const LinearProgressIndicator(),
      if (error != null) TextButton(onPressed: busy ? null : () => load(), child: Text("$error · ${t('Reload', 'Recargar')}")),
      Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [
        if (current == null) ...[
          Text(t('Scan one source at a time. Recall reads message details and your own RecallCatalogV1 files. Originals stay in Telegram.',
            'Analiza una fuente cada vez. Recall lee los datos de los mensajes y tus archivos RecallCatalogV1. Los originales se quedan en Telegram.')),
          if (!busy && sources.isEmpty) Text(t('Select and save a group, channel or topic first.', 'Selecciona y guarda antes un grupo, canal o tema.')),
          for (final source in sources) sourceTile(source),
        ] else ...[
          if (!busy && records.isEmpty) Text(t('No more items', 'No hay más elementos')),
          for (final row in records) recordTile(row),
        ],
      ])),
      if (current != null) Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(icon: const Icon(Icons.chevron_left), onPressed: busy || offset == 0 ? null : () => load(source: current, start: offset - 50)),
        Text('${1 + offset ~/ 50}'),
        IconButton(icon: const Icon(Icons.chevron_right), onPressed: busy || records.length < 50 ? null : () => load(source: current, start: offset + 50)),
      ]),
    ])),
  );
}
