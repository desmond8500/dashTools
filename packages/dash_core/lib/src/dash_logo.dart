import 'package:material_ui/material_ui.dart';

/// Icône de l'application DashTools.
class DashLogo extends StatelessWidget {
  const DashLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/logo.png',
    package: 'dash_core',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
  );
}
