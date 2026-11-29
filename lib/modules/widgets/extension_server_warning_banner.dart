import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flower_power/modules/more/settings/browse/extension_server/extension_server_utils.dart';
import 'package:flower_power/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:flower_power/providers/l10n_providers.dart';
import 'package:flower_power/utils/extensions/build_context_extensions.dart';
import 'package:flower_power/utils/platform_utils.dart';

class ExtensionServerWarningBanner extends ConsumerWidget {
  const ExtensionServerWarningBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isDesktop) return const SizedBox.shrink();

    final installedAsync = ref.watch(isExtensionServerInstalledStreamProvider);

    final outdatedVersion = ref
        .watch(outdatedExtensionServerVersionStreamProvider)
        .value;

    return installedAsync.when(
      data: (isInstalled) {
        final l10n = context.l10n;
        if (!isInstalled) {
          return _ServerBanner(
            title: l10n.android_proxy_server_mihon,
            body: l10n.extension_server_intro_with_jre,
            icon: Icons.download_outlined,
            actionLabel: l10n.download,
          );
        }
        if (outdatedVersion != null) {
          return _ServerBanner(
            title: l10n.extension_server_outdated_title,
            body: l10n.extension_server_outdated_body(
              minimumExtensionServerVersion,
              outdatedVersion,
            ),
            icon: Icons.system_update_alt,
            actionLabel: l10n.update_files,
          );
        }
        return const SizedBox.shrink();
      },
      error: (error, stackTrace) => const SizedBox.shrink(),
      loading: () => const SizedBox.shrink(),
    );
  }
}

class _ServerBanner extends StatelessWidget {
  const _ServerBanner({
    required this.title,
    required this.body,
    required this.icon,
    required this.actionLabel,
  });

  final String title;
  final String body;
  final IconData icon;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.amber.withValues(alpha: 0.5),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: Colors.amber,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(fontSize: 12, color: context.secondaryColor),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.amber,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => context.push('/extensionServer'),
            icon: Icon(icon, size: 18),
            label: Text(
              actionLabel,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
