import 'package:flutter/material.dart';

import '../widgets/design_frame_view.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DesignFrameView(
      assetPath: 'design/frames/02_home.png',
      designHeight: 1748,
      visibleDesignHeight: 1488,
    );
  }
}
