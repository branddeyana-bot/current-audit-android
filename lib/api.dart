// Phone API of the CURRENT AUDIT office server (desktop app v0.16.0, app/net/mobile.py).
//   frame = "CM1" + nonce(12) + AES-256-GCM(key, JSON, aad "CM1") (ciphertext followed by the 16-byte tag)
//   key   = SHA-256("CurrentAudit Mobile v1" + pairing key, upper-case letters/digits only)
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const magic = [0x43, 0x4D, 0x31]; // "CM1"

String normaliseKey(String key) =>
    key.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

Future<List<int>> mobileKey(String pairingKey) async {
  final k = normaliseKey(pairingKey);
  if (k.length < 12) throw ApiError('The pairing key is too short.');
  final h = await Sha256().hash([...utf8.encode('CurrentAudit Mobile v1'), ...utf8.encode(k)]);
  return h.bytes;
}

final _aes = AesGcm.with256bits();
final _rnd = Random.secure();

Future<Uint8List> seal(List<int> key, Map<String, dynamic> obj) async {
  final nonce = List<int>.generate(12, (_) => _rnd.nextInt(256));
  final box = await _aes.encrypt(utf8.encode(jsonEncode(obj)),
      secretKey: SecretKey(key), nonce: nonce, aad: magic);
  return Uint8List.fromList([...magic, ...nonce, ...box.cipherText, ...box.mac.bytes]);
}

Future<Map<String, dynamic>> openFrame(List<int> key, List<int> frame) async {
  if (frame.length < 31 || frame[0] != magic[0] || frame[1] != magic[1] || frame[2] != magic[2]) {
    throw ApiError('Not a CURRENT AUDIT reply.');
  }
  final nonce = frame.sublist(3, 15);
  final body = frame.sublist(15);
  final box = SecretBox(body.sublist(0, body.length - 16),
      nonce: nonce, mac: Mac(body.sublist(body.length - 16)));
  try {
    final plain = await _aes.decrypt(box, secretKey: SecretKey(key), aad: magic);
    return jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
  } on SecretBoxAuthenticationError {
    throw ApiError('The pairing does not match the office server. Pair the phone again.');
  }
}

class ApiError implements Exception {
  ApiError(this.message, {this.signedOut = false, this.needsOtp = false});
  final String message;
  final bool signedOut;
  final bool needsOtp;
  @override
  String toString() => message;
}

class Pairing {
  Pairing(this.name, this.urls, this.key);
  final String name;
  final List<String> urls;
  final String key;

  static Pairing fromQr(String text) {
    final j = jsonDecode(text) as Map<String, dynamic>;
    if (j['app'] != 'CURRENT AUDIT' || j['v'] != 1) {
      throw ApiError('This QR code is not from CURRENT AUDIT (Configuration → LAN Server → Pair a phone).');
    }
    return Pairing(j['name'] as String? ?? 'Office', List<String>.from(j['urls'] as List), j['key'] as String);
  }

  Map<String, dynamic> toJson() => {'name': name, 'urls': urls, 'key': key};
  static Pairing fromJson(Map<String, dynamic> j) =>
      Pairing(j['name'] as String, List<String>.from(j['urls'] as List), j['key'] as String);
}

/// Where the screens get their data: the office server (Api) or a backup opened on the phone (ViewerSource).
abstract class Source {
  Future<Map<String, dynamic>> call(String action, [Map<String, dynamic> args = const {}]);

  /// true = a read-only backup: no dates to choose, no entries.
  bool get isSnapshot => false;
}

/// One office server. Tries each address (LAN first, then the internet address) and remembers the one that works.
class Api extends Source {
  Api(this.pairing);
  final Pairing pairing;
  List<int>? _key;
  String? token;
  String? working;
  Map<String, dynamic>? user;

  @override
  Future<Map<String, dynamic>> call(String action, [Map<String, dynamic> args = const {}]) async {
    _key ??= await mobileKey(pairing.key);
    final body = await seal(_key!, {'action': action, 'token': token, ...args});
    final order = [if (working != null) working!, ...pairing.urls.where((u) => u != working)];
    Object? last;
    for (final base in order) {
      try {
        final r = await http
            .post(Uri.parse('${base.replaceAll(RegExp(r'/+$'), '')}/m1'), body: body)
            .timeout(Duration(seconds: base.startsWith('https') ? 30 : 6));
        if (r.statusCode == 403) throw ApiError('The pairing key does not match this office server. Pair again.');
        if (r.statusCode != 200) throw ApiError('Office server answered ${r.statusCode}.');
        working = base;
        final out = await openFrame(_key!, r.bodyBytes);
        if (out['ok'] != true) {
          if (out['signed_out'] == true) token = null;
          throw ApiError(out['error']?.toString() ?? 'Failed.',
              signedOut: out['signed_out'] == true, needsOtp: out['needs_otp'] == true);
        }
        return out;
      } on ApiError {
        rethrow;
      } catch (e) {
        last = e;
      }
    }
    throw ApiError('Cannot reach the office server ($last). Check Wi-Fi or the internet address.');
  }

  Future<Map<String, dynamic>> login(String username, String password, String otp, String device) async {
    final r = await call('login', {'username': username, 'password': password, 'otp': otp, 'device': device});
    token = r['token'] as String;
    user = r['user'] as Map<String, dynamic>;
    return r;
  }

  // ---------------------------------------------------------------- saved pairing / session
  static Future<Api?> restore() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString('pairing');
    if (s == null) return null;
    final api = Api(Pairing.fromJson(jsonDecode(s) as Map<String, dynamic>));
    api.token = p.getString('token');
    api.working = p.getString('working');
    return api;
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('pairing', jsonEncode(pairing.toJson()));
    if (token != null) {
      await p.setString('token', token!);
    } else {
      await p.remove('token');
    }
    if (working != null) await p.setString('working', working!);
  }

  static Future<void> forget() async {
    final p = await SharedPreferences.getInstance();
    for (final k in ['pairing', 'token', 'working', 'company', 'queue']) {
      await p.remove(k);
    }
  }
}

/// Receipts / payments typed with no network wait here and are sent later. Each has its own id, so sending
/// twice never makes two vouchers (the server returns the first one).
class OutBox {
  static Future<List<Map<String, dynamic>>> load() async {
    final p = await SharedPreferences.getInstance();
    return (jsonDecode(p.getString('queue') ?? '[]') as List).cast<Map<String, dynamic>>();
  }

  static Future<void> store(List<Map<String, dynamic>> q) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('queue', jsonEncode(q));
  }

  static String newId() =>
      List<int>.generate(16, (_) => _rnd.nextInt(256)).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// Returns (sent, errors).
  static Future<(int, List<String>)> flush(Api api) async {
    final q = await load();
    final keep = <Map<String, dynamic>>[];
    final errors = <String>[];
    var sent = 0;
    for (final v in q) {
      try {
        await api.call('post_voucher', v);
        sent++;
      } on ApiError catch (e) {
        if (e.message.startsWith('Cannot reach') || e.signedOut) {
          keep.add(v);
        } else {
          errors.add('${v['kind']} ${v['date']}: ${e.message}');
        }
      }
    }
    await store(keep);
    return (sent, errors);
  }
}
