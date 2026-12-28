import 'package:flutter/widgets.dart';

import '../ai/assistant.dart';
import '../device/picking.dart';

/// Hands the assistant and the file picker to every page.
class UltraGbtScope extends InheritedNotifier<Assistant> {
  const UltraGbtScope({
    super.key,
    required Assistant assistant,
    required this.picking,
    required super.child,
  }) : super(notifier: assistant);

  final FilePicking picking;
}

extension UltraGbtContext on BuildContext {
  /// The assistant, rebuilding this widget whenever it changes.
  Assistant watchAssistant() =>
      dependOnInheritedWidgetOfExactType<UltraGbtScope>()!.notifier!;

  /// The assistant, for use when something is pressed.
  Assistant get assistant =>
      getInheritedWidgetOfExactType<UltraGbtScope>()!.notifier!;

  FilePicking get picking =>
      getInheritedWidgetOfExactType<UltraGbtScope>()!.picking;
}
