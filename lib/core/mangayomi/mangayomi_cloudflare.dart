import '../mihon/mihon_extension_service.dart';

class MangayomiCloudflare {
  static Future<void> solve(String url) async {
    await MihonExtensionService.solveCloudflare(url);
  }
}
