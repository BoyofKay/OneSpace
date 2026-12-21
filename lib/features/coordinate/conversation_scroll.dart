import 'package:material_ui/material_ui.dart';

/// For discussions below a variable-height detail page. ListView may only know
/// an estimated extent when the first frame is drawn. Follow corrections until
/// the last message is visible, unless the user takes control of scrolling.
class InlineThreadScroll extends ScrollController {
  bool get readingLatest =>
      hasClients && position.hasContentDimensions && position.extentAfter < 60;

  void showLatest({int attempts = 5}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!hasClients ||
          position.isScrollingNotifier.value ||
          !position.hasContentDimensions ||
          position.extentAfter <= 1) {
        return;
      }
      jumpTo(position.maxScrollExtent);
      if (attempts > 1) showLatest(attempts: attempts - 1);
    });
  }
}
