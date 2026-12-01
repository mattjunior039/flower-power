import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flower_power/l10n/generated/app_localizations.dart';
import 'package:flower_power/models/source.dart';
import 'package:flower_power/providers/l10n_providers.dart';
import 'package:flower_power/services/extension_check.dart';
import 'package:flower_power/services/get_source_baseurl.dart';
import 'package:flower_power/utils/extensions/build_context_extensions.dart';

/// User-facing name, explanation and icon for an [ExtensionIssue].
extension ExtensionIssueText on ExtensionIssue {
  String title(AppLocalizations l10n) => switch (this) {
    ExtensionIssue.none => '',
    ExtensionIssue.needsSetup => l10n.ext_issue_setup,
    ExtensionIssue.cloudflare => l10n.ext_issue_cloudflare,
    ExtensionIssue.serverDown => l10n.ext_issue_server,
    ExtensionIssue.siteDown => l10n.ext_issue_site_down,
    ExtensionIssue.timeout => l10n.ext_issue_timeout,
    ExtensionIssue.broken => l10n.ext_issue_broken,
    ExtensionIssue.empty => l10n.ext_issue_empty,
  };

  String hint(AppLocalizations l10n) => switch (this) {
    ExtensionIssue.none => '',
    ExtensionIssue.needsSetup => l10n.ext_issue_setup_hint,
    ExtensionIssue.cloudflare => l10n.ext_issue_cloudflare_hint,
    ExtensionIssue.serverDown => l10n.ext_issue_server_hint,
    ExtensionIssue.siteDown => l10n.ext_issue_site_down_hint,
    ExtensionIssue.timeout => l10n.ext_issue_timeout_hint,
    ExtensionIssue.broken => l10n.ext_issue_broken_hint,
    ExtensionIssue.empty => l10n.ext_issue_empty_hint,
  };

  IconData get icon => switch (this) {
    ExtensionIssue.none => Icons.check_circle_outline,
    ExtensionIssue.needsSetup => Icons.tune,
    ExtensionIssue.cloudflare => Icons.shield_outlined,
    ExtensionIssue.serverDown => Icons.dns_outlined,
    ExtensionIssue.siteDown => Icons.cloud_off_outlined,
    ExtensionIssue.timeout => Icons.hourglass_empty,
    ExtensionIssue.broken => Icons.extension_off_outlined,
    ExtensionIssue.empty => Icons.inbox_outlined,
  };

  /// Whether there is something for the user to do besides retrying.
  bool get hasFix =>
      this == ExtensionIssue.needsSetup ||
      this == ExtensionIssue.cloudflare ||
      this == ExtensionIssue.serverDown;
}

/// [issue]'s hint for [error], or the iPhone-specific one when the extension
/// needs a native library the iOS extension server can't load.
String extensionIssueHint(
  Object error,
  ExtensionIssue issue,
  AppLocalizations l10n,
) => Platform.isIOS && isMissingZstdError(error)
    ? l10n.ext_issue_ios_native_lib_hint
    : issue.hint(l10n);

/// Title and hint of [error]'s issue as one line, for toasts.
String extensionIssueMessage(Object error, AppLocalizations l10n) {
  final issue = classifyExtensionError(error);
  return '${issue.title(l10n)}. ${extensionIssueHint(error, issue, l10n)}';
}

/// Runs the fix for [issue] on [source] and returns once the user is back:
/// opens the extension's settings, the site in the built-in browser (where
/// the Cloudflare clearance cookie gets stored), or the extension server
/// screen. Returns an updated [Source] when the settings screen hands one
/// back.
Future<Source?> runExtensionIssueFix(
  BuildContext context,
  WidgetRef ref,
  ExtensionIssue issue,
  Source source,
) async {
  switch (issue) {
    case ExtensionIssue.needsSetup:
      final res = await context.push('/extension_detail', extra: source);
      return res is Source ? res : null;
    case ExtensionIssue.cloudflare:
      final baseUrl = ref.read(sourceBaseUrlProvider(source: source));
      await context.push(
        '/mangawebview',
        extra: {
          'url': baseUrl,
          'sourceId': source.id.toString(),
          'title': '',
          'hasCloudFlare': true,
        },
      );
      return null;
    case ExtensionIssue.serverDown:
      await context.push('/extensionServer');
      return null;
    default:
      return null;
  }
}

/// Explains why [source] failed and offers the fix, then calls [onRetry]
/// once the user comes back from it (e.g. after passing Cloudflare). Shows
/// nothing for errors it can't attribute to a fixable cause unless
/// [showUnfixable] is set.
class ExtensionIssueBanner extends ConsumerWidget {
  const ExtensionIssueBanner({
    super.key,
    required this.error,
    required this.source,
    required this.onRetry,
    this.showUnfixable = false,
  });

  final Object error;
  final Source source;

  /// Called after the fix, with the updated source when settings changed it.
  final void Function(Source? updated) onRetry;
  final bool showUnfixable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = l10nLocalizations(context)!;
    final issue = classifyExtensionError(error);
    if (issue == ExtensionIssue.none || (!issue.hasFix && !showUnfixable)) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final button = issue.hasFix
        ? FilledButton.tonal(
            onPressed: () async {
              final updated = await runExtensionIssueFix(
                context,
                ref,
                issue,
                source,
              );
              onRetry(updated);
            },
            child: Text(issueActionLabel(issue, l10n)),
          )
        : null;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // On a phone the button beside the text squeezes the title onto
          // several lines, so it moves underneath.
          final wide = constraints.maxWidth >= 500;
          final row = Row(
            children: [
              Icon(issue.icon, color: scheme.onSecondaryContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      issue.title(l10n),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      extensionIssueHint(error, issue, l10n),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.secondaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (wide && button != null) ...[const SizedBox(width: 8), button],
            ],
          );
          if (wide || button == null) return row;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [row, const SizedBox(height: 10), button],
          );
        },
      ),
    );
  }
}

String issueActionLabel(ExtensionIssue issue, AppLocalizations l10n) =>
    switch (issue) {
      ExtensionIssue.needsSetup => l10n.ext_action_settings,
      ExtensionIssue.cloudflare => l10n.ext_action_site,
      ExtensionIssue.serverDown => l10n.ext_action_server,
      _ => l10n.ext_check_again,
    };
