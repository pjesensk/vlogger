import 'package:freezed_annotation/freezed_annotation.dart';

part 'failures.freezed.dart';

/// Base failure class for the application.
/// Uses freezed for exhaustive pattern matching.
@freezed
sealed class Failure with _$Failure {
  const factory Failure.bluetooth({
    required String message,
  }) = BluetoothFailure;

  const factory Failure.obd({
    required String message,
    String? rawResponse,
  }) = ObdFailure;

  const factory Failure.database({
    required String message,
  }) = DatabaseFailure;

  const factory Failure.network({
    required String message,
    int? statusCode,
  }) = NetworkFailure;

  const factory Failure.unexpected({
    required String message,
  }) = UnexpectedFailure;
}
