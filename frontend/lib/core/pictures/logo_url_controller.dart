import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'picture_download.dart';

@immutable
class LogoUrlState {
  const LogoUrlState({this.busy = false, this.failure});

  final bool busy;

  /// Why the last download didn't give a picture. Cleared by the next one.
  final PictureDownloadFailure? failure;
}

/// Downloads a logo from an address the user pasted, for the same
/// crop step as a picked file.
///
/// Nothing is fetched until the user confirms the address; the crop step
/// then takes it like any other picture.
class LogoUrlController extends Notifier<LogoUrlState> {
  @override
  LogoUrlState build() => const LogoUrlState();

  /// Downloads and decodes the picture at [address]. Returns `null` when it
  /// was refused; [state] then says why.
  Future<ui.Image?> fetch(String address) async {
    state = const LogoUrlState(busy: true);
    try {
      final image = await downloadPicture(ref, address);
      state = const LogoUrlState();
      return image;
    } on PictureDownloadFailure catch (failure) {
      state = LogoUrlState(failure: failure);
      return null;
    } catch (_) {
      state = const LogoUrlState(failure: PictureDownloadFailure.unreachable);
      return null;
    }
  }
}

final logoUrlControllerProvider =
    NotifierProvider.autoDispose<LogoUrlController, LogoUrlState>(
      LogoUrlController.new,
    );
