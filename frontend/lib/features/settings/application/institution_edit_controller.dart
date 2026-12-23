import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Rect;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/changes/data_change.dart';
import '../../../core/pictures/pictures.dart';
import '../data/institutions_repository.dart';

@immutable
class InstitutionEditState {
  const InstitutionEditState({this.busy = false, this.failure});

  /// A picture is being read or cropped.
  final bool busy;

  /// Why the last picture was refused. Cleared by the next attempt.
  final PictureUploadFailure? failure;
}

/// Prepares an institution's new logo and saves the edit. Nothing is sent
/// before [save]: the form holds the cropped picture until then.
class InstitutionEditController extends Notifier<InstitutionEditState> {
  @override
  InstitutionEditState build() => const InstitutionEditState();

  /// Opens the picker and decodes the file for the crop step. Returns `null`
  /// when the user cancelled or the file was refused; [state] then says why.
  Future<ui.Image?> pick() => _picture(() => pickPicture(ref));

  /// The [crop] of [image] as a PNG, or `null` when it could not be drawn.
  Future<Uint8List?> crop(ui.Image image, Rect crop) =>
      _picture(() => ref.read(pictureImagingProvider).cropToPng(image, crop));

  Future<void> save(
    String institution, {
    required String name,
    required bool merge,
    LogoChange? logo,
  }) async {
    await ref
        .read(institutionsRepositoryProvider)
        .update(institution, name: name, merge: merge, logo: logo);
    ref.reportChange(DataChange.institutions);
  }

  Future<T?> _picture<T>(Future<T?> Function() action) async {
    state = const InstitutionEditState(busy: true);
    try {
      final result = await action();
      state = const InstitutionEditState();
      return result;
    } on PictureUploadFailure catch (failure) {
      state = InstitutionEditState(failure: failure);
    } catch (_) {
      state = const InstitutionEditState(failure: PictureUploadFailure.generic);
    }
    return null;
  }
}

final institutionEditControllerProvider =
    NotifierProvider.autoDispose<
      InstitutionEditController,
      InstitutionEditState
    >(InstitutionEditController.new);
