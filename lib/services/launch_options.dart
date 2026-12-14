/// Options passed on the command line of a desktop launch, for a shortcut
/// that opens Fathom a set way: `--tv` (the TV interface), `--fullscreen`,
/// `--scale=150` (Interface Size in percent). They last for that launch only
/// and never change what's saved in settings, so one shortcut can open the
/// TV setup and another the everyday window.
class LaunchOptions {
  const LaunchOptions({this.tv = false, this.fullscreen = false, this.scale});

  final bool tv;
  final bool fullscreen;

  /// The interface size for this launch (1.5 = 150%), or null to use the one
  /// in settings.
  final double? scale;

  /// The smallest and largest Interface Size the setting offers.
  static const minScale = 0.75;
  static const maxScale = 2.0;

  /// Reads the arguments. Unknown ones are ignored (the desktop and file
  /// managers can pass their own), and a size out of range is clamped.
  /// `--scale` takes a percent (`150`, `150%`) or a factor (`1.5`, `2`).
  static LaunchOptions parse(List<String> args) {
    var tv = false;
    var fullscreen = false;
    double? scale;
    for (var i = 0; i < args.length; i++) {
      final a = args[i].trim().toLowerCase();
      if (a == '--tv') {
        tv = true;
      } else if (a == '--fullscreen') {
        fullscreen = true;
      } else if (a.startsWith('--scale=')) {
        scale = _scale(a.substring('--scale='.length)) ?? scale;
      } else if (a == '--scale' && i + 1 < args.length) {
        final next = _scale(args[i + 1].trim());
        if (next != null) {
          scale = next;
          i++;
        }
      }
    }
    return LaunchOptions(tv: tv, fullscreen: fullscreen, scale: scale);
  }

  static double? _scale(String raw) {
    final s = raw.endsWith('%') ? raw.substring(0, raw.length - 1) : raw;
    final n = double.tryParse(s);
    if (n == null || n.isNaN || n <= 0) return null;
    // A factor above 4 is surely a percent: 2 means 200%, 150 means 150%.
    final factor = (raw.endsWith('%') || n > 4) ? n / 100 : n;
    return factor.clamp(minScale, maxScale).toDouble();
  }
}

/// This launch's options, set once by main() before the app starts.
LaunchOptions launchOptions = const LaunchOptions();
