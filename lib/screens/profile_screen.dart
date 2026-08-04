import 'package:flutter/material.dart';

import '../widgets/design_frame_view.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DesignFrameView(
      assetPath: 'design/frames/04_profile.png',
      designHeight: 1748,
      visibleDesignHeight: 1488,
    );
  }
}
