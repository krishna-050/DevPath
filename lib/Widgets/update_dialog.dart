import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dev_path/services/app_update_service.dart';

Future<void> showUpdateDialog(AppUpdateService service) async {
  await Get.dialog(
    AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      icon: const Icon(
        Icons.system_update_alt_rounded,
        size: 48,
        color: Colors.deepPurple,
      ),
      title: Text(
        service.updateTitle,
        textAlign: TextAlign.center,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            service.updateMessage,
            textAlign: TextAlign.center,
          ),
          if (service.latestVersion.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Version ${service.latestVersion}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Get.back(),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: () async {
            try {
              final uri = Uri.tryParse(service.updateUrl);

              if (uri == null ||
                  uri.scheme != 'https' ||
                  uri.host.isEmpty) {
                throw Exception('Invalid update URL');
              }

              final opened = await launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
              );

              if (!opened) {
                throw Exception('Could not open update page');
              }
            } catch (_) {
              Get.snackbar(
                'Update unavailable',
                'The update page could not be opened.',
                snackPosition: SnackPosition.BOTTOM,
              );
            }
          },
          child: const Text('Update Now'),
        ),
      ],
    ),
    barrierDismissible: false,
  );
}
