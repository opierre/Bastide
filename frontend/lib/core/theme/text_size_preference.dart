/// The app's text size, chosen in Settings › Préférences and stored on the
/// user. Every size of the type scale grows together, from the type scale of
/// `docs/design/00-design-system.md` §3 as written; large is the default.
enum TextSizePreference {
  large,
  xlarge;

  /// Reads the backend's `text_size` field. Anything unknown falls back to
  /// large.
  static TextSizePreference fromWire(String? value) => switch (value) {
    'xlarge' => xlarge,
    _ => large,
  };

  String get wire => name;
}
