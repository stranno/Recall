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
          Text(t('Choose sources for future indexing. This version only saves your selection.',
              'Elige fuentes para la futura indexación. Esta versión solo guarda la selección.')),
          ListTile(title: Text(t('Groups, channels and topics', 'Grupos, canales y temas')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _Sources(state['account'] as int)))),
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
