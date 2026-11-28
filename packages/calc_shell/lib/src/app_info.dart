import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

/// Who the app is: given once by each app, used by the feedback form and
/// the About page.
class AppInfo {
  const AppInfo({
    required this.id,
    required this.name,
    required this.version,
    this.build,
    this.models,
    this.site = 'https://rpnclassic.xyz',
    this.docs,
    this.privacy = 'https://rpnclassic.xyz/privacy',
    this.feedbackUrl = 'https://rpnclassic.xyz/api/feedback',
    this.trademarks = defaultTrademarks,
    this.aboutLines = const [],
    this.maxStateChars = 200 * 1024,
  });

  /// Short id, sent with feedback ('app' and the x-rpn-app header):
  /// 'voyager', 'pioneer', 'classic'.
  final String id;

  /// The product name: 'Voyager RPN'.
  final String name;

  /// The version shown and sent: '1.0.0'. Apps pass it from
  /// `--dart-define=APP_VERSION=…` at release time.
  final String version;

  /// The build, when there is one ('42', a git hash…).
  final String? build;

  /// The models, as one line on the About page: 'HP-10C · 11C · 12C · 15C · 16C'.
  final String? models;

  /// Links on the About page; [docs] is left out when null.
  final String site;
  final String? docs;
  final String privacy;

  /// Where feedback reports go (the rpnclassic.xyz site).
  final String feedbackUrl;

  /// The trademark line, as in the site's footer.
  final String trademarks;

  /// Extra sentences on the About page, under the version.
  final List<String> aboutLines;

  /// The largest state (characters of JSON) the feedback server accepts
  /// (the site's limit).
  final int maxStateChars;

  /// 'Version 1.0.0 (build 42)'.
  String get versionLine =>
      'Version $version${build == null || build!.isEmpty ? '' : ' (build $build)'}';

  static const defaultTrademarks =
      'HP and the calculator model names are trademarks of HP Inc. This app '
      'is an independent re-creation, not affiliated with or endorsed by HP, '
      'and it contains no HP code.';
}

/// Opens [url] in the browser; false when that was not possible.
Future<bool> openLink(String url) async {
  try {
    return await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    return false;
  }
}

/// The navigator of [context], or a clear error when [context] is gone. The
/// usual cause: called from a MENU sheet's builder after `Navigator.pop`,
/// which unmounts the sheet's context. Pass the screen's own context.
NavigatorState navigatorFor(BuildContext context, String caller) {
  NavigatorState? nav;
  try {
    if (context.mounted) nav = Navigator.of(context);
  } catch (_) {}
  if (nav != null) return nav;
  throw FlutterError(
    '$caller: the context is no longer mounted. Pass the calculator '
    "screen's context, not that of a sheet or page that was just closed.",
  );
}
