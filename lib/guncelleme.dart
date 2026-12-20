import 'dart:convert';
import 'dart:io';

const int buildNo = int.fromEnvironment('BUILD', defaultValue: 0);
/// Telefonda APK, Windows'ta zip indirilir.
final String apkUrl = Platform.isWindows
    ? 'https://github.com/ibrahimsivas5826-afk/dartex-ai/releases/latest/download/dartex-ai-windows.zip'
    : 'https://github.com/ibrahimsivas5826-afk/dartex-ai/releases/latest/download/dartex-ai.apk';

/// GitHub'daki son sürümün numarası; ulaşılamazsa null.
Future<int?> sonSurum() async {
  try {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    final req = await client.getUrl(Uri.parse(
        'https://api.github.com/repos/ibrahimsivas5826-afk/dartex-ai/releases/tags/son-surum'));
    req.headers.set('Accept', 'application/vnd.github+json');
    req.headers.set('User-Agent', 'dartex-ai');
    final res = await req.close().timeout(const Duration(seconds: 8));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return null;
    final j = jsonDecode(body) as Map<String, dynamic>;
    final m = RegExp(r'surum:(\d+)').firstMatch('${j['body'] ?? ''}');
    return m == null ? null : int.parse(m.group(1)!);
  } catch (_) {
    return null;
  }
}
