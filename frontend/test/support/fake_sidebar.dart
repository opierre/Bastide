import 'package:bastide/core/navigation/sidebar_controller.dart';

/// The sidebar already collapsed, for the panel's « nav réduite » state.
class FakeCollapsedSidebar extends SidebarCollapsed {
  @override
  bool build() => true;
}
