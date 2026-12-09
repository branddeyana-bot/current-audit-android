// CURRENT AUDIT Viewer (edition 5): opens encrypted backups made by the desktop (v0.19.0, app/core/backup_crypto.py).
//   key   = PBKDF2-HMAC-SHA256(password, salt, iterations) → 32 bytes
//   entry = nonce(12) + AES-256-GCM(key, zlib(data), aad = entry name) + tag(16)
//   check = the same over "CURRENT AUDIT" (aad "check", not compressed): a wrong password is told apart.
// The phone reads only manifest.json and view.json.enc; the database inside a full backup is never opened.
import 'dart:convert';
import 'dart:io' show zlib;

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';

import 'api.dart' show ApiError;

final _aes = AesGcm.with256bits();

class PhoneBackup {
  PhoneBackup(this.manifest, this.viewBlob);
  final Map<String, dynamic> manifest;
  final List<int> viewBlob;

  String get company => manifest['company_name'] as String? ?? 'Company';
  String get createdAt => manifest['created_at'] as String? ?? '';

  /// Reads a full backup (.cabak from Google Drive / Downloads) or the small file the PC shares over Wi-Fi.
  static PhoneBackup fromZip(List<int> bytes) {
    Archive arc;
    try {
      arc = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw ApiError('This is not a CURRENT AUDIT backup file (.cabak).');
    }
    final m = arc.findFile('manifest.json');
    if (m == null) throw ApiError('This is not a CURRENT AUDIT backup file (.cabak).');
    final manifest = jsonDecode(utf8.decode(m.content as List<int>)) as Map<String, dynamic>;
    if (manifest['format'] != 'CURRENT AUDIT company backup') {
      throw ApiError('This is not a CURRENT AUDIT company backup.');
    }
    if (manifest['encryption'] == null) {
      throw ApiError('This backup is not encrypted. On the PC: Backup → Encrypt backups with a password, then '
          'take a new backup.');
    }
    final v = arc.findFile('view.json.enc');
    if (v == null) {
      throw ApiError('This backup has no phone view. On the PC tick "Include a read-only view for the phone" '
          'and take a new backup.');
    }
    return PhoneBackup(manifest, List<int>.from(v.content as List<int>));
  }

  Map<String, dynamic> toJson() => {'manifest': manifest, 'view': base64Encode(viewBlob)};
  static PhoneBackup fromJson(Map<String, dynamic> j) =>
      PhoneBackup((j['manifest'] as Map).cast<String, dynamic>(), base64Decode(j['view'] as String));

  /// The phone view (dashboard, ledgers, statements, reports) - throws ApiError on a wrong password.
  Future<Map<String, dynamic>> open(String password) async {
    final h = (manifest['encryption'] as Map).cast<String, dynamic>();
    if (h['alg'] != 'AES-256-GCM' || h['kdf'] != 'PBKDF2-SHA256') {
      throw ApiError('This backup needs a newer CURRENT AUDIT Viewer.');
    }
    final pbkdf2 = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: (h['iterations'] as num).toInt(), bits: 256);
    final sk = await pbkdf2.deriveKeyFromPassword(password: password, nonce: base64Decode(h['salt'] as String));
    final key = await sk.extractBytes();
    try {
      final check = await _decrypt(key, base64Decode(h['check'] as String), 'check');
      if (utf8.decode(check) != 'CURRENT AUDIT') throw ApiError('Wrong backup password.');
    } on SecretBoxAuthenticationError {
      throw ApiError('Wrong backup password.');
    }
    try {
      final raw = zlib.decode(await _decrypt(key, viewBlob, 'view'));
      final view = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
      if (view['format'] != 'CURRENT AUDIT phone view') throw ApiError('Unknown phone view in this backup.');
      return view;
    } on SecretBoxAuthenticationError {
      throw ApiError('The backup file is damaged.');
    }
  }
}

Future<List<int>> _decrypt(List<int> key, List<int> blob, String aad) {
  if (blob.length < 12 + 16) throw ApiError('The backup file is damaged.');
  final nonce = blob.sublist(0, 12);
  final body = blob.sublist(12);
  final box = SecretBox(body.sublist(0, body.length - 16), nonce: nonce, mac: Mac(body.sublist(body.length - 16)));
  return _aes.decrypt(box, secretKey: SecretKey(key), aad: utf8.encode(aad));
}

/// QR shown by the PC: Backup → Share with phone (Wi-Fi).
class ShareQr {
  ShareQr(this.name, this.urls, this.token);
  final String name;
  final List<String> urls;
  final String token;

  static ShareQr parse(String text) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      throw ApiError('Not a CURRENT AUDIT code.');
    }
    if (j['app'] != 'CURRENT AUDIT' || j['kind'] != 'viewer') {
      throw ApiError('Scan the code from Backup → Share with phone on the PC.');
    }
    return ShareQr(j['name'] as String? ?? 'PC', List<String>.from(j['urls'] as List), j['token'] as String);
  }
}
