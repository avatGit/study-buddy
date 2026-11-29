import 'package:material_ui/material_ui.dart';

class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key});

  static const backgroundColor = Color(0xFF1E1B4B);

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: backgroundColor,
    body: SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image(
              image: AssetImage('assets/branding/study-buddy-logo.png'),
              width: 216,
              height: 216,
              fit: BoxFit.contain,
            ),
            SizedBox(height: 20),
            Text(
              'StudyBuddy',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Apprenons ensemble.',
              style: TextStyle(color: Color(0xFFD9DBF3), fontSize: 15),
            ),
            SizedBox(height: 32),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
