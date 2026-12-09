// CURRENT AUDIT for Android: companion of the office server (Intermediate / Final editions, edition 4) and,
// built with --dart-define=CA_VIEWER=true, CURRENT AUDIT Viewer: read-only backup viewer (edition 5, v0.19.0).
import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'viewer.dart';

const viewerOnly = bool.fromEnvironment('CA_VIEWER');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterCryptography.enable();          // native PBKDF2 / AES-GCM (fast password check on the phone)
  runApp(const CurrentAuditApp());
}

const brand = Color(0xFF0B5D3B);

class CurrentAuditApp extends StatelessWidget {
  const CurrentAuditApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: viewerOnly ? 'CURRENT AUDIT Viewer' : 'CURRENT AUDIT',
        theme: ThemeData(colorSchemeSeed: brand, useMaterial3: true),
        darkTheme: ThemeData(colorSchemeSeed: brand, brightness: Brightness.dark, useMaterial3: true),
        home: viewerOnly ? const ViewerStart() : const Start(),
      );
}

// ---------------------------------------------------------------- formatting
final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
String money(num paise) => _inr.format(paise / 100);
String drcr(num paise) => paise == 0 ? '0.00' : '${_inr.format(paise.abs() / 100)} ${paise > 0 ? 'Dr' : 'Cr'}';
String iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
String show(String isoDate) {
  try {
    return DateFormat('dd-MM-yyyy').format(DateTime.parse(isoDate));
  } catch (_) {
    return isoDate;
  }
}

void toast(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

// ---------------------------------------------------------------- start: pair → sign in → company
class Start extends StatefulWidget {
  const Start({super.key});
  @override
  State<Start> createState() => _StartState();
}

class _StartState extends State<Start> {
  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    final api = await Api.restore();
    if (!mounted) return;
    if (api == null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PairPage()));
    } else if (api.token == null) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => LoginPage(api: api)));
    } else {
      try {
        final r = await api.call('companies');
        if (!mounted) return;
        _openCompany(context, api, (r['companies'] as List).cast<Map<String, dynamic>>());
      } on ApiError catch (e) {
        if (!mounted) return;
        if (e.signedOut) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => LoginPage(api: api)));
        } else {
          _openCompany(context, api, const [], offlineError: e.message);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

Future<void> _openCompany(BuildContext context, Api api, List<Map<String, dynamic>> companies,
    {String? offlineError}) async {
  final p = await SharedPreferences.getInstance();
  final saved = p.getString('company');
  Map<String, dynamic>? pick;
  if (companies.isEmpty && saved != null) {
    pick = {'uid': saved, 'name': p.getString('company_name') ?? 'Company'};
  } else if (companies.length == 1) {
    pick = companies.first;
  } else {
    pick = companies.where((c) => c['uid'] == saved).firstOrNull;
  }
  if (!context.mounted) return;
  if (pick == null) {
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => CompanyPage(api: api, companies: companies)));
    return;
  }
  await p.setString('company', pick['uid'] as String);
  await p.setString('company_name', pick['name'] as String);
  if (!context.mounted) return;
  Navigator.pushReplacement(
      context, MaterialPageRoute(builder: (_) => Home(api: api, company: pick!, offlineError: offlineError)));
}

class PairPage extends StatefulWidget {
  const PairPage({super.key});
  @override
  State<PairPage> createState() => _PairPageState();
}

class _PairPageState extends State<PairPage> {
  final _url = TextEditingController(text: 'http://192.168.1.');
  final _key = TextEditingController();
  bool _scanning = false;
  bool _busy = false;

  Future<void> _use(Pairing p) async {
    setState(() => _busy = true);
    final api = Api(p);
    try {
      await api.call('hello');
      await api.save();
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => LoginPage(api: api)));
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
        appBar: AppBar(title: const Text('Scan the office QR')),
        body: MobileScanner(onDetect: (cap) {
          final raw = cap.barcodes.firstOrNull?.rawValue;
          if (raw == null) return;
          setState(() => _scanning = false);
          try {
            _use(Pairing.fromQr(raw));
          } on Object catch (e) {
            toast(context, e is ApiError ? e.message : 'Not a CURRENT AUDIT code.');
          }
        }),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Pair with the office')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('On the office PC: Configuration → LAN Server → Start server → Pair a phone…'),
        const SizedBox(height: 16),
        FilledButton.icon(
            onPressed: _busy ? null : () => setState(() => _scanning = true),
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan QR code')),
        const SizedBox(height: 28),
        const Text('Or type it in', style: TextStyle(fontWeight: FontWeight.bold)),
        TextField(controller: _url, decoration: const InputDecoration(labelText: 'Server address (http://IP:47321 or https://…)')),
        TextField(controller: _key, decoration: const InputDecoration(labelText: 'Pairing key')),
        const SizedBox(height: 12),
        OutlinedButton(
            onPressed: _busy ? null : () => _use(Pairing('Office', [_url.text.trim()], _key.text.trim())),
            child: const Text('Connect')),
      ]),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.api});
  final Api api;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _u = TextEditingController();
  final _p = TextEditingController();
  final _otp = TextEditingController();
  bool _needOtp = false;
  bool _busy = false;

  Future<void> _login() async {
    setState(() => _busy = true);
    try {
      final r = await widget.api.login(_u.text.trim(), _p.text, _otp.text.trim(), 'Android');
      await widget.api.save();
      if (!mounted) return;
      _openCompany(context, widget.api, (r['companies'] as List).cast<Map<String, dynamic>>());
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _needOtp = _needOtp || e.needsOtp);
      toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Sign in · ${widget.api.pairing.name}'), actions: [
          IconButton(
              tooltip: 'Pair again',
              icon: const Icon(Icons.link_off),
              onPressed: () async {
                await Api.forget();
                if (context.mounted) {
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PairPage()));
                }
              })
        ]),
        body: AutofillGroup(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            TextField(controller: _u, decoration: const InputDecoration(labelText: 'Username'),
                autofillHints: const [AutofillHints.username]),
            TextField(controller: _p, obscureText: true, decoration: const InputDecoration(labelText: 'Password'),
                autofillHints: const [AutofillHints.password], onSubmitted: (_) => _login()),
            if (_needOtp)
              TextField(controller: _otp, keyboardType: TextInputType.number, maxLength: 6,
                  decoration: const InputDecoration(labelText: 'Authenticator code')),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _login, child: const Text('Sign in')),
          ]),
        ),
      );
}

class CompanyPage extends StatelessWidget {
  const CompanyPage({super.key, required this.api, required this.companies});
  final Api api;
  final List<Map<String, dynamic>> companies;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Choose a company')),
        body: ListView(children: [
          for (final c in companies)
            ListTile(
              title: Text(c['name'] as String),
              subtitle: c['fy_start'] != null ? Text('FY ${show(c['fy_start'])} to ${show(c['fy_end'])}') : null,
              onTap: () async {
                final p = await SharedPreferences.getInstance();
                await p.setString('company', c['uid'] as String);
                await p.setString('company_name', c['name'] as String);
                if (context.mounted) {
                  Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => Home(api: api, company: c)));
                }
              },
            )
        ]),
      );
}

// ---------------------------------------------------------------- home
class Home extends StatefulWidget {
  const Home({super.key, required this.api, required this.company, this.offlineError});
  final Api api;
  final Map<String, dynamic> company;
  final String? offlineError;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;
  String get uid => widget.company['uid'] as String;

  @override
  void initState() {
    super.initState();
    if (widget.offlineError != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => toast(context, widget.offlineError!));
    }
    _flush();
  }

  Future<void> _flush() async {
    final (sent, errors) = await OutBox.flush(widget.api);
    if (!mounted) return;
    if (sent > 0) toast(context, '$sent saved entr${sent == 1 ? 'y' : 'ies'} sent to the office.');
    if (errors.isNotEmpty) toast(context, errors.join('\n'));
  }

  Future<void> _signOut() async {
    try {
      await widget.api.call('logout');
    } catch (_) {}
    widget.api.token = null;
    await widget.api.save();
    if (mounted) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => LoginPage(api: widget.api)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardTab(api: widget.api, uid: uid),
      LedgersTab(api: widget.api, uid: uid),
      ReportsTab(api: widget.api, uid: uid),
      EntryTab(api: widget.api, uid: uid),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(widget.company['name'] as String), actions: [
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'company') {
              final r = await widget.api.call('companies');
              if (context.mounted) {
                Navigator.pushReplacement(context, MaterialPageRoute(
                    builder: (_) => CompanyPage(api: widget.api,
                        companies: (r['companies'] as List).cast<Map<String, dynamic>>())));
              }
            } else if (v == 'out') {
              _signOut();
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'company', child: Text('Change company')),
            PopupMenuItem(value: 'out', child: Text('Sign out')),
          ],
        )
      ]),
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Ledgers'),
          NavigationDestination(icon: Icon(Icons.table_chart_outlined), label: 'Reports'),
          NavigationDestination(icon: Icon(Icons.add_card), label: 'Entry'),
        ],
      ),
    );
  }
}

/// Loads with a spinner, shows the error with a retry button.
class Loader extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});
  final Future<Map<String, dynamic>> Function() load;
  final Widget Function(Map<String, dynamic>) builder;
  @override
  State<Loader> createState() => _LoaderState();
}

class _LoaderState extends State<Loader> {
  late Future<Map<String, dynamic>> _f = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) {
            return Center(
                child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(s.error.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => setState(() => _f = widget.load()), child: const Text('Try again')),
              ]),
            ));
          }
          return RefreshIndicator(
              onRefresh: () async {
                setState(() => _f = widget.load());
                await _f;
              },
              child: widget.builder(s.data!));
        },
      );
}

class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key, required this.api, required this.uid});
  final Source api;
  final String uid;
  @override
  Widget build(BuildContext context) => Loader(
        load: () => api.call('dashboard', {'company': uid}),
        builder: (d) => ListView(padding: const EdgeInsets.all(12), children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in (d['kpis'] as List).cast<Map<String, dynamic>>())
              SizedBox(
                width: (MediaQuery.of(context).size.width - 32) / 2,
                child: Card(
                    child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(k['label'] as String, style: Theme.of(context).textTheme.labelMedium),
                    const SizedBox(height: 6),
                    Text(money(k['paise'] as num), style: Theme.of(context).textTheme.titleMedium),
                  ]),
                )),
              ),
          ]),
          const SizedBox(height: 16),
          Text('Latest vouchers', style: Theme.of(context).textTheme.titleSmall),
          for (final v in (d['latest'] as List).cast<Map<String, dynamic>>())
            ListTile(
              dense: true,
              title: Text('${v['type']} ${v['no']}'),
              subtitle: Text('${show(v['date'])} · ${v['particulars']}'),
              trailing: Text(money(v['paise'] as num)),
            ),
        ]),
      );
}

class LedgersTab extends StatefulWidget {
  const LedgersTab({super.key, required this.api, required this.uid});
  final Source api;
  final String uid;
  @override
  State<LedgersTab> createState() => _LedgersTabState();
}

class _LedgersTabState extends State<LedgersTab> {
  String _q = '';
  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search ledgers'),
              onSubmitted: (v) => setState(() => _q = v.trim())),
        ),
        Expanded(
          child: Loader(
            key: ValueKey(_q),
            load: () => widget.api.call('ledgers', {'company': widget.uid, 'search': _q}),
            builder: (d) => ListView(children: [
              for (final l in (d['ledgers'] as List).cast<Map<String, dynamic>>())
                ListTile(
                  title: Text(l['name'] as String),
                  trailing: Text(drcr(l['balance'] as num)),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ReportPage(api: widget.api, uid: widget.uid, name: 'ledger',
                              title: l['name'] as String, extra: {'ledger_id': l['id']}))),
                )
            ]),
          ),
        ),
      ]);
}

class ReportsTab extends StatelessWidget {
  const ReportsTab({super.key, required this.api, required this.uid});
  final Source api;
  final String uid;
  static const reports = [
    ('trial_balance', 'Trial Balance', Icons.balance),
    ('profit_loss', 'Profit & Loss', Icons.trending_up),
    ('balance_sheet', 'Balance Sheet', Icons.account_balance),
    ('day_book', 'Day Book', Icons.today),
    ('cash', 'Cash Book', Icons.payments_outlined),
    ('bank', 'Bank Book', Icons.account_balance_wallet_outlined),
  ];
  @override
  Widget build(BuildContext context) => ListView(children: [
        for (final (key, title, icon) in reports)
          ListTile(
            leading: Icon(icon),
            title: Text(title),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ReportPage(api: api, uid: uid, name: key, title: title))),
          )
      ]);
}

class ReportPage extends StatefulWidget {
  const ReportPage(
      {super.key, required this.api, required this.uid, required this.name, required this.title, this.extra = const {}});
  final Source api;
  final String uid;
  final String name;
  final String title;
  final Map<String, dynamic> extra;
  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  late DateTimeRange _range;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final fyStart = DateTime(now.month >= 4 ? now.year : now.year - 1, 4, 1);
    _range = widget.name == 'day_book'
        ? DateTimeRange(start: DateTime(now.year, now.month, 1), end: now)
        : DateTimeRange(start: fyStart, end: now);
  }

  String _cell(dynamic v, String kind) {
    if (v == null) return '';
    if (kind == 'money' && v is num) return v == 0 ? '' : money(v);
    if (kind == 'drcr' && v is num) return v == 0 ? '' : drcr(v);
    if (kind == 'date' && v is String) return show(v);
    return v.toString();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title), actions: [
          if (!widget.api.isSnapshot)
          TextButton.icon(
            icon: const Icon(Icons.date_range),
            label: Text('${DateFormat('dd-MM-yy').format(_range.start)} – ${DateFormat('dd-MM-yy').format(_range.end)}'),
            onPressed: () async {
              final r = await showDateRangePicker(
                  context: context, firstDate: DateTime(2017, 4, 1), lastDate: DateTime(2100), initialDateRange: _range);
              if (r != null) setState(() => _range = r);
            },
          )
        ]),
        body: Loader(
          key: ValueKey('${_range.start}${_range.end}'),
          load: () => widget.api.call('report', {
            'company': widget.uid,
            'name': widget.name,
            'from': iso(_range.start),
            'to': iso(_range.end),
            ...widget.extra,
          }),
          builder: (d) {
            final r = d['report'] as Map<String, dynamic>;
            final cols = (r['columns'] as List).cast<Map<String, dynamic>>();
            final rows = (r['rows'] as List).cast<Map<String, dynamic>>();
            final first = cols.first;
            final rest = cols.skip(1).toList();
            Widget line(Map<String, dynamic> cells, {int level = 0, bool bold = false}) {
              final style = bold ? const TextStyle(fontWeight: FontWeight.bold) : null;
              return Padding(
                padding: EdgeInsets.fromLTRB(12.0 + 12 * level, 6, 12, 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_cell(cells[first['key']], first['kind'] as String), style: style),
                  Wrap(spacing: 14, children: [
                    for (final c in rest)
                      if (_cell(cells[c['key']], c['kind'] as String).isNotEmpty)
                        Text('${c['title']}: ${_cell(cells[c['key']], c['kind'] as String)}',
                            style: (style ?? const TextStyle()).copyWith(fontSize: 12)),
                  ]),
                ]),
              );
            }

            return ListView(children: [
              if ((r['subtitle'] as String? ?? '').isNotEmpty)
                Padding(padding: const EdgeInsets.all(12), child: Text(r['subtitle'] as String)),
              for (final row in rows)
                line((row['cells'] as Map).cast<String, dynamic>(),
                    level: row['level'] as int? ?? 0,
                    bold: const {'group', 'heading', 'subtotal', 'total'}.contains(row['style'])),
              if ((r['totals'] as Map).isNotEmpty) ...[
                const Divider(),
                line({first['key'] as String: r['totals_label'], ...(r['totals'] as Map).cast<String, dynamic>()},
                    bold: true),
              ],
              for (final n in (r['notes'] as List? ?? const []))
                Padding(padding: const EdgeInsets.all(12), child: Text(n.toString())),
              if (r['truncated'] == true)
                const Padding(padding: EdgeInsets.all(12), child: Text('Showing the first 2,000 lines.')),
            ]);
          },
        ),
      );
}

// ---------------------------------------------------------------- quick receipt / payment
class EntryTab extends StatefulWidget {
  const EntryTab({super.key, required this.api, required this.uid});
  final Api api;
  final String uid;
  @override
  State<EntryTab> createState() => _EntryTabState();
}

class _EntryTabState extends State<EntryTab> {
  String _kind = 'RECEIPT';
  DateTime _date = DateTime.now();
  int? _party;
  int? _cash;
  final _amount = TextEditingController();
  final _narr = TextEditingController();
  List<Map<String, dynamic>> _ledgers = [];
  List<Map<String, dynamic>> _books = [];
  bool _busy = false;
  int _queued = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = await OutBox.load();
    setState(() => _queued = q.length);
    try {
      final l = await widget.api.call('ledgers', {'company': widget.uid});
      final b = await widget.api.call('cash_bank', {'company': widget.uid});
      if (!mounted) return;
      setState(() {
        _books = (b['ledgers'] as List).cast<Map<String, dynamic>>();
        final bookIds = _books.map((x) => x['id']).toSet();
        _ledgers = (l['ledgers'] as List).cast<Map<String, dynamic>>().where((x) => !bookIds.contains(x['id'])).toList();
        _cash ??= _books.isNotEmpty ? _books.first['id'] as int : null;
      });
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _save() async {
    final paise = ((double.tryParse(_amount.text.replaceAll(',', '')) ?? 0) * 100).round();
    if (_party == null || _cash == null || paise <= 0) {
      toast(context, 'Choose the party, the cash / bank account and an amount.');
      return;
    }
    final v = {
      'company': widget.uid,
      'kind': _kind,
      'uid': OutBox.newId(),
      'date': iso(_date),
      'party_ledger_id': _party,
      'cash_ledger_id': _cash,
      'amount_paise': paise,
      'narration': _narr.text.trim(),
    };
    setState(() => _busy = true);
    try {
      final r = await widget.api.call('post_voucher', v);
      if (!mounted) return;
      toast(context, 'Saved: ${r['voucher']['type']} ${r['voucher']['no']}');
      _amount.clear();
      _narr.clear();
    } on ApiError catch (e) {
      if (e.message.startsWith('Cannot reach')) {
        final q = await OutBox.load();
        q.add(v);
        await OutBox.store(q);
        if (!mounted) return;
        setState(() => _queued = q.length);
        _amount.clear();
        _narr.clear();
        toast(context, 'No connection: saved on the phone, it will be sent when the office is reachable.');
      } else if (mounted) {
        toast(context, e.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'RECEIPT', label: Text('Receipt'), icon: Icon(Icons.call_received)),
            ButtonSegment(value: 'PAYMENT', label: Text('Payment'), icon: Icon(Icons.call_made)),
          ],
          selected: {_kind},
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Date: ${DateFormat('dd-MM-yyyy').format(_date)}'),
          trailing: const Icon(Icons.edit_calendar),
          onTap: () async {
            final d = await showDatePicker(
                context: context, firstDate: DateTime(2017, 4, 1), lastDate: DateTime(2100), initialDate: _date);
            if (d != null) setState(() => _date = d);
          },
        ),
        DropdownButtonFormField<int>(
          value: _party,
          isExpanded: true,
          decoration: InputDecoration(labelText: _kind == 'RECEIPT' ? 'Received from' : 'Paid to'),
          items: [for (final l in _ledgers) DropdownMenuItem(value: l['id'] as int, child: Text(l['name'] as String))],
          onChanged: (v) => setState(() => _party = v),
        ),
        DropdownButtonFormField<int>(
          value: _cash,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Cash / bank'),
          items: [for (final l in _books) DropdownMenuItem(value: l['id'] as int, child: Text(l['name'] as String))],
          onChanged: (v) => setState(() => _cash = v),
        ),
        TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount (₹)')),
        TextField(controller: _narr, decoration: const InputDecoration(labelText: 'Narration')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Save')),
        if (_queued > 0) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.cloud_upload_outlined),
            label: Text('Send $_queued saved entr${_queued == 1 ? 'y' : 'ies'}'),
            onPressed: () async {
              final (sent, errors) = await OutBox.flush(widget.api);
              final q = await OutBox.load();
              if (!context.mounted) return;
              setState(() => _queued = q.length);
              toast(context, errors.isEmpty ? '$sent sent.' : errors.join('\n'));
            },
          ),
        ],
      ]);
}
