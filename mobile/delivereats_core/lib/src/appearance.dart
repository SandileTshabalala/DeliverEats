import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark, or follow the phone, like the sun/moon button on the website.
/// The choice is kept on the phone.
class Appearance extends ChangeNotifier {
  static const _key = 'delivereats_theme';

  ThemeMode mode = ThemeMode.system;

  Future<void> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      mode = ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
      notifyListeners();
    } catch (_) {
      // no saved choice: follow the phone
    }
  }

  Future<void> set(ThemeMode value) async {
    if (value == mode) return;
    mode = value;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString(_key, value.name);
    } catch (_) {}
  }

  /// The sun/moon button: switch to the other one of what is showing now.
  Future<void> flip(BuildContext context) =>
      set(Theme.of(context).brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
}

/// Sun (in dark mode) / moon (in light mode) button. Needs an [Appearance] provider above it.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: dark ? 'Light mode' : 'Dark mode',
      onPressed: () => context.read<Appearance>().flip(context),
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
    );
  }
}

/// "Appearance: System / Light / Dark" for the Account screen.
class AppearancePicker extends StatelessWidget {
  const AppearancePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<Appearance>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.contrast),
            SizedBox(width: 16),
            Text('Appearance', style: TextStyle(fontSize: 16)),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.phone_android, size: 18)),
                ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined, size: 18)),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined, size: 18)),
              ],
              selected: {appearance.mode},
              onSelectionChanged: (choice) => appearance.set(choice.first),
            ),
          ),
        ]),
      ),
    );
  }
}
