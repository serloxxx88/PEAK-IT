import 'package:flutter/material.dart';

import '../widgets/design_frame_view.dart';

class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DesignFrameView(
      assetPath: 'design/frames/03_statistics.png',
      designHeight: 2574,
      visibleDesignHeight: 2306,
      scrollable: true,
    );
  }
}
