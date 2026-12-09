// CURRENT AUDIT Viewer (edition 5, v0.19.0): read-only view of an encrypted desktop backup.
// Get a backup: fetch it from the Foundation PC over the same Wi-Fi (Backup → Share with phone), or open a .cabak
// file from Google Drive / Downloads with the phone's file picker. The password is asked every time it is opened
// and never stored; the last backup's encrypted view is kept on the phone so it opens without the PC.
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'backup.dart';
import 'main.dart';

/// Answers the screens' calls from the backup's phone view (same shapes as the office server's phone API).
class ViewerSource extends Source {
  ViewerSource(this.view);
  final Map<String, dynamic> view;

  @override
  bool get isSnapshot => true;

  @override
  Future<Map<String, dynamic>> call(String action, [Map<String, dynamic> args = const {}]) async {
    switch (action) {
      case 'dashboard':
        return (view['dashboard'] as Map).cast<String, dynamic>();
      case 'ledgers':
        final q = (args['search'] as String? ?? '').toLowerCase();
        final all = (view['ledgers'] as List).cast<Map<String, dynamic>>();
        return {'ledgers': q.isEmpty ? all : all.where((l) => (l['name'] as String).toLowerCase().contains(q)).toList()};
      case 'report':
        final name = args['name'] as String?;
        final r = name == 'ledger'
            ? (view['statements'] as Map)['${args['ledger_id']}']
            : (view['reports'] as Map)[name];
        if (r == null) throw ApiError('This report is not in the backup.');
        return {'report': r};
    }
    throw ApiError('A backup is read-only.');
  }
}

Future<File> _lastFile() async => File('${(await getApplicationDocumentsDirectory()).path}/last_backup.json');

Future<PhoneBackup?> loadLast() async {
  try {
    final f = await _lastFile();
    if (!await f.exists()) return null;
    return PhoneBackup.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
  } catch (_) {
    return null;
  }
}

Future<void> saveLast(PhoneBackup b) async => (await _lastFile()).writeAsString(jsonEncode(b.toJson()));

class ViewerStart extends StatefulWidget {
  const ViewerStart({super.key});
  @override
  State<ViewerStart> createState() => _ViewerStartState();
}

class _ViewerStartState extends State<ViewerStart> {
  PhoneBackup? _last;
  bool _busy = false;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    loadLast().then((b) => mounted ? setState(() => _last = b) : null);
  }

  Future<void> _open(PhoneBackup b, {bool keep = true}) async {
    final pw = await askPassword(context, b);
    if (pw == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final view = await b.open(pw);
      if (keep) await saveLast(b);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => ViewerHome(backup: b, view: view)))
          .then((_) => loadLast().then((x) => mounted ? setState(() => _last = x) : null));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFile() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    final bytes = r?.files.single.bytes;
    if (bytes == null) return;
    try {
      await _open(PhoneBackup.fromZip(bytes));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _fetch(ShareQr q) async {
    setState(() => _busy = true);
    Object? last;
    try {
      for (final base in q.urls) {
        try {
          final r = await http
              .get(Uri.parse('$base/v1/backup'), headers: {'X-CA-Token': q.token})
              .timeout(const Duration(seconds: 20));
          if (r.statusCode != 200) {
            String msg = 'The PC answered ${r.statusCode}.';
            try {
              msg = (jsonDecode(r.body) as Map)['error'] as String? ?? msg;
            } catch (_) {}
            throw ApiError(msg);
          }
          final b = PhoneBackup.fromZip(r.bodyBytes);
          if (mounted) setState(() => _busy = false);
          await _open(b);
          return;
        } on ApiError {
          rethrow;
        } catch (e) {
          last = e;
        }
      }
      throw ApiError('Cannot reach the PC ($last). Phone and PC must be on the same Wi-Fi, and Share with phone '
          'must be open on the PC.');
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_scanning) {
      return Scaffold(
        appBar: AppBar(title: const Text('Scan the code on the PC')),
        body: MobileScanner(onDetect: (cap) {
          final raw = cap.barcodes.firstOrNull?.rawValue;
          if (raw == null || !_scanning) return;
          setState(() => _scanning = false);
          try {
            _fetch(ShareQr.parse(raw));
          } on ApiError catch (e) {
            toast(context, e.message);
          }
        }),
      );
    }
    final last = _last;
    return Scaffold(
      appBar: AppBar(title: const Text('CURRENT AUDIT Viewer')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Read-only view of your CURRENT AUDIT books from an encrypted backup. Nothing can be changed here.'),
        const SizedBox(height: 20),
        if (last != null) ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.lock_outline),
              title: Text(last.company),
              subtitle: Text('Backup of ${last.createdAt.replaceAll('T', ' ')}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy ? null : () => _open(last, keep: false),
            ),
          ),
          const SizedBox(height: 16),
        ],
        FilledButton.icon(
            onPressed: _busy ? null : () => setState(() => _scanning = true),
            icon: const Icon(Icons.wifi),
            label: const Text('Fetch from PC (same Wi-Fi)')),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 6, 4, 16),
          child: Text('On the PC: Backup & Restore → Share with phone (Wi-Fi), then scan its code.',
              style: TextStyle(fontSize: 12)),
        ),
        OutlinedButton.icon(
            onPressed: _busy ? null : _pickFile,
            icon: const Icon(Icons.folder_open),
            label: const Text('Open a backup file (Google Drive, Downloads…)')),
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
          child: Text('Keep the PC\'s backup folder inside your Google Drive folder; the phone\'s file picker opens '
              'Drive directly.', style: TextStyle(fontSize: 12)),
        ),
        if (_busy) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      ]),
    );
  }
}

Future<String?> askPassword(BuildContext context, PhoneBackup b) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(b.company),
      content: TextField(
        controller: c,
        obscureText: true,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Backup password'),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Open')),
      ],
    ),
  );
}

class ViewerHome extends StatefulWidget {
  const ViewerHome({super.key, required this.backup, required this.view});
  final PhoneBackup backup;
  final Map<String, dynamic> view;
  @override
  State<ViewerHome> createState() => _ViewerHomeState();
}

class _ViewerHomeState extends State<ViewerHome> {
  int _tab = 0;
  late final ViewerSource src = ViewerSource(widget.view);

  @override
  Widget build(BuildContext context) {
    final comp = (widget.view['company'] as Map).cast<String, dynamic>();
    final period = (widget.view['period'] as Map).cast<String, dynamic>();
    final uid = comp['uid'] as String;
    final pages = [
      DashboardTab(api: src, uid: uid),
      LedgersTab(api: src, uid: uid),
      ReportsTab(api: src, uid: uid),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(comp['name'] as String? ?? widget.backup.company),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(22),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text('Backup ${widget.backup.createdAt.replaceAll('T', ' ')} · '
                '${show(period['from'] as String)} to ${show(period['to'] as String)} · read-only',
                style: const TextStyle(fontSize: 12)),
          ),
        ),
      ),
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Ledgers'),
          NavigationDestination(icon: Icon(Icons.table_chart_outlined), label: 'Reports'),
        ],
      ),
    );
  }
}
