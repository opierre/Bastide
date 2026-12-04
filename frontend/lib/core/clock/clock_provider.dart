import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The app's one wall clock: everything that reasons about « today » reads it
/// here rather than calling [DateTime.now], so a test can pin the date with
/// `clockProvider.overrideWithValue(() => DateTime(2026, 5, 31))`.
///
/// A function rather than a [DateTime], so each read is the current instant
/// and a long-running session never keeps a stale « today ».
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
