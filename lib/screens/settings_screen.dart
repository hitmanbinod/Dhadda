import 'package:flutter/material.dart';

import '../sync/lan_host.dart';
import '../sync/link_sync.dart';
import '../widgets/page_top_bar.dart';
import 'menu_screen.dart';

/// Pushed Settings route: the shared pushed-page header over the menu
/// content.
class SettingsScreen extends StatefulWidget {
  final LinkEngine engine;
  final LanHostController? host;

  const SettingsScreen({
    super.key,
    required this.engine,
    this.host,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            PageTopBar(
              backKey: const Key('settings-back'),
              title: 'Settings',
              scrollController: _scroll,
            ),
            Expanded(
              child: MenuScreen(
                engine: widget.engine,
                host: widget.host ?? lanHost,
                scrollController: _scroll,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
