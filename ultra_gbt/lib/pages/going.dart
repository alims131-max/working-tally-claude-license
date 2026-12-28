import 'package:material_ui/material_ui.dart';

/// Opens [page]. Does nothing when this screen has already been left, which
/// makes a double tap count once.
Future<void> goTo(BuildContext context, Widget page) async {
  if (!context.mounted || !_isOnTop(context)) return;
  await Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => page));
}

/// Goes back one screen, also when tapped twice.
void goBack(BuildContext context) {
  if (_isOnTop(context)) Navigator.of(context).pop();
}

bool _isOnTop(BuildContext context) => ModalRoute.isCurrentOf(context) ?? true;
