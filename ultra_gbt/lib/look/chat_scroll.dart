import 'package:flutter/widgets.dart';

/// Scrolls a chat whose newest answer is still growing.
///
/// At the end of the chat it follows the new words. Once someone scrolls up to
/// read, the text under their eyes stands still. The scroll view has to be
/// reversed, with the newest messages before its `center`.
class ChatScrollController extends ScrollController {
  bool _follows = true;

  /// Whether the newest words are in view.
  bool get atNewest => _follows;

  void showNewest() {
    _follows = true;
    if (hasClients) position.jumpTo(position.minScrollExtent);
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _ChatScrollPosition(
    this,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

class _ChatScrollPosition extends ScrollPositionWithSingleContext {
  _ChatScrollPosition(
    this._owner, {
    required super.physics,
    required super.context,
    super.oldPosition,
  });

  final ChatScrollController _owner;

  @override
  void didStartScroll() {
    _owner._follows = false;
    super.didStartScroll();
  }

  @override
  void didEndScroll() {
    _owner._follows = pixels <= minScrollExtent + 4;
    super.didEndScroll();
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (!_owner._follows || pixels == minScrollExtent) {
      return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
    }
    correctPixels(minScrollExtent);
    super.applyContentDimensions(minScrollExtent, maxScrollExtent);
    return false; // Lay out again from the new position, in this same frame.
  }
}
