import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:package_info_plus/package_info_plus.dart';

class AppUpdateService {
  final FirebaseRemoteConfig _config = FirebaseRemoteConfig.instance;

  Future<bool> isUpdateAvailable() async {
    try {
      await _config.setDefaults(
        const {
          'update_enabled': false,
          'latest_build': 0,
          'latest_version': "",
          'update_title': 'New Update Available!',
          'update_message': 'Update Learning Path to get the latest features.',
          'update_url': ''
        },
      );
      await _config.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: Duration.zero,
        ),
      );

      await _config.fetchAndActivate();

      final info = await PackageInfo.fromPlatform();
      final installedBuild = int.tryParse(info.buildNumber);
      final latestBuild = _config.getInt('latest_build');
      final updateEnabled = _config.getBool('update_enabled');

      return updateEnabled &&
          installedBuild != null &&
          latestBuild > installedBuild;
    } catch (_) {
      return false;
    }
  }

  String get latestVersion => _config.getString('latest_version');
  String get updateMessage => _config.getString('update_message');
  String get updateUrl => _config.getString('update_url');
  String get updateTitle => _config.getString('update_title');
}
