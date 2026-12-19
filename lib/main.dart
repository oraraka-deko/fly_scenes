import 'package:material_ui/material_ui.dart';

import 'screens/character_screen.dart';

void main() => runApp(const CharacterApp());

class CharacterApp extends StatelessWidget {
  const CharacterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Character Scene',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const CharacterScreen(),
    );
  }
}
