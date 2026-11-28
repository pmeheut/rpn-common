import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'page_header.dart';

/// MENU → About: the app's name and version, its links (site, documentation,
/// privacy), the open-source licences and the trademark line.
///
/// [context] must be the calculator screen's, not the MENU sheet's (see
/// [navigatorFor]).
Future<void> showAbout(BuildContext context, {required AppInfo app}) =>
    navigatorFor(
      context,
      'showAbout',
    ).push(MaterialPageRoute<void>(builder: (context) => AboutPage(app: app)));

class AboutPage extends StatelessWidget {
  const AboutPage({required this.app, this.open = openLink, super.key});
  final AppInfo app;

  /// Opens a link; tests replace it.
  final Future<bool> Function(String url) open;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget link(IconData icon, String title, String url) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(url.replaceFirst(RegExp('^https?://'), '')),
      trailing: const Icon(Icons.open_in_new, size: 18),
      onTap: () async {
        if (!await open(url) && context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Could not open $url')));
        }
      },
    );
    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(),
        title: const Text('About'),
        actions: const [CloseAll()],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(app.name, style: t.headlineSmall),
            if (app.models case final m?) ...[
              const SizedBox(height: 4),
              Text(m, style: t.titleSmall),
            ],
            const SizedBox(height: 4),
            SelectableText(app.versionLine, style: t.bodyMedium),
            for (final line in app.aboutLines) ...[
              const SizedBox(height: 8),
              Text(line, style: t.bodyMedium),
            ],
            const SizedBox(height: 16),
            link(Icons.public, 'Website', app.site),
            if (app.docs case final d?)
              link(Icons.menu_book_outlined, 'Documentation', d),
            link(Icons.privacy_tip_outlined, 'Privacy', app.privacy),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.description_outlined),
              title: const Text('Open-source licences'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showLicensePage(
                context: context,
                applicationName: app.name,
                applicationVersion: app.versionLine,
              ),
            ),
            const SizedBox(height: 16),
            Text(app.trademarks, style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}
