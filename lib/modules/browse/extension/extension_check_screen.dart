import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flower_power/models/source.dart';
import 'package:flower_power/modules/browse/extension/widgets/extension_issue_banner.dart';
import 'package:flower_power/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:flower_power/providers/l10n_providers.dart';
import 'package:flower_power/repositories/source_repository.dart';
import 'package:flower_power/services/extension_check.dart';
import 'package:flower_power/services/m_extension_server.dart';
import 'package:flower_power/utils/extensions/build_context_extensions.dart';

/// Runs every installed extension through browse -> search -> details and
/// lists which work and which don't, with the reason and its fix.
class ExtensionCheckScreen extends ConsumerStatefulWidget {
  const ExtensionCheckScreen({super.key});

  @override
  ConsumerState<ExtensionCheckScreen> createState() =>
      _ExtensionCheckScreenState();
}

class _ExtensionCheckScreenState extends ConsumerState<ExtensionCheckScreen> {
  static const _concurrency = 4;
  static const _stepTimeout = Duration(seconds: 30);

  final _results = <int, ExtensionCheckResult>{};
  final _checking = <int>{};
  List<Source> _sources = [];
  int _run = 0; // bumps on "check again" so stale workers stop
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAll());
  }

  @override
  void dispose() {
    _run++;
    super.dispose();
  }

  List<Source> _installed() => SourceRepository()
      .getAllOrInstalled(installedOnly: true)
      .where((s) => s.isLocal != true && !(s.name == 'local' && s.lang == ''))
      .toList();

  Future<void> _ensureServer() async {
    if (_sources.any((s) => s.sourceCodeLanguage == SourceCodeLanguage.mihon)) {
      try {
        await MExtensionServerPlatform(ref).startServer();
      } catch (_) {}
    }
  }

  Future<void> _checkAll() async {
    final run = ++_run;
    setState(() {
      _sources = _installed();
      _results.clear();
      _checking.clear();
      _running = true;
    });
    await _ensureServer();
    final queue = [..._sources];
    Future<void> worker() async {
      while (queue.isNotEmpty && run == _run && mounted) {
        await _checkOne(queue.removeAt(0), run);
      }
    }

    await Future.wait(List.generate(_concurrency, (_) => worker()));
    if (mounted && run == _run) setState(() => _running = false);
  }

  Future<void> _checkOne(Source source, int run) async {
    final id = source.id!;
    setState(() => _checking.add(id));
    final result = await checkExtension(
      source,
      proxyServer: ref.read(androidProxyServerStateProvider),
      stepTimeout: _stepTimeout,
      includeVideo: false,
    );
    if (!mounted || run != _run) return;
    setState(() {
      _checking.remove(id);
      _results[id] = result;
    });
  }

  Future<void> _fixAndRecheck(ExtensionCheckResult r) async {
    final updated = await runExtensionIssueFix(context, ref, r.issue, r.source);
    if (!mounted) return;
    if (r.issue == ExtensionIssue.serverDown) {
      await _ensureServer();
      if (!mounted) return;
    }
    final source =
        updated ?? SourceRepository().getById(r.source.id!) ?? r.source;
    await _checkOne(source, _run);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final done = _results.length;
    final total = _sources.length;
    final attention = _results.values.where((r) => !r.works).toList()
      ..sort((a, b) {
        final byIssue = a.issue.index.compareTo(b.issue.index);
        return byIssue != 0
            ? byIssue
            : (a.source.name ?? '').compareTo(b.source.name ?? '');
      });
    final working = _results.values.where((r) => r.works).toList()
      ..sort((a, b) => (a.source.name ?? '').compareTo(b.source.name ?? ''));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.ext_check_title),
        actions: [
          IconButton(
            tooltip: l10n.ext_check_again,
            onPressed: _running ? null : _checkAll,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              l10n.ext_check_subtitle,
              style: TextStyle(color: context.secondaryColor, fontSize: 13),
            ),
          ),
          if (_running) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(l10n.ext_check_progress(done, total)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(
                value: total == 0 ? null : done / total,
              ),
            ),
          ],
          if (attention.isNotEmpty) ...[
            _header(context, l10n.ext_check_attention(attention.length)),
            for (final r in attention) _resultTile(context, r),
          ],
          if (working.isNotEmpty) ...[
            _header(context, l10n.ext_check_working(working.length)),
            for (final r in working) _resultTile(context, r),
          ],
          for (final s in _sources.where((s) => _checking.contains(s.id)))
            ListTile(
              leading: const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              title: Text(_name(s)),
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: context.primaryColor,
      ),
    ),
  );

  String _name(Source s) =>
      (s.lang?.isNotEmpty ?? false) ? '${s.name} (${s.lang})' : '${s.name}';

  Widget _resultTile(BuildContext context, ExtensionCheckResult r) {
    final l10n = l10nLocalizations(context)!;
    final scheme = Theme.of(context).colorScheme;
    final rechecking = _checking.contains(r.source.id);
    if (r.works) {
      return ListTile(
        leading: Icon(Icons.check_circle_outline, color: scheme.primary),
        title: Text(_name(r.source)),
        subtitle: Text(
          '${(r.totalMs / 1000).toStringAsFixed(1)} s',
          style: TextStyle(color: context.secondaryColor),
        ),
      );
    }
    return ExpansionTile(
      leading: Icon(r.issue.icon, color: scheme.error),
      title: Text(_name(r.source)),
      subtitle: Text(
        '${r.issue.title(l10n)} · ${r.issue.hint(l10n)}',
        style: TextStyle(color: context.secondaryColor, fontSize: 12),
      ),
      trailing: rechecking
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : FilledButton.tonal(
              onPressed: () => r.issue.hasFix
                  ? _fixAndRecheck(r)
                  : _checkOne(r.source, _run),
              child: Text(issueActionLabel(r.issue, l10n)),
            ),
      children: [
        if (r.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SelectableText(
              r.error!.replaceAll(RegExp(r'\s+'), ' ').trim(),
              style: TextStyle(fontSize: 12, color: context.secondaryColor),
            ),
          ),
      ],
    );
  }
}
