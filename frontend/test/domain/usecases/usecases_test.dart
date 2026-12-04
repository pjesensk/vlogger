import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:vlogger_app/core/errors/failures.dart';
import 'package:vlogger_app/domain/entities/dtc.dart';
import 'package:vlogger_app/domain/repositories/bluetooth_repository.dart';
import 'package:vlogger_app/domain/repositories/obd_repository.dart';
import 'package:vlogger_app/domain/usecases/clear_dtc.dart';
import 'package:vlogger_app/domain/usecases/connect_obd.dart';
import 'package:vlogger_app/domain/usecases/disconnect_obd.dart';
import 'package:vlogger_app/domain/usecases/discover_devices.dart';
import 'package:vlogger_app/domain/usecases/read_dtc.dart';
import 'package:vlogger_app/domain/usecases/read_pending_dtc.dart';

class MockObdRepository extends Mock implements ObdRepository {}

class MockBluetoothRepository extends Mock implements BluetoothRepository {}

void main() {
  late MockObdRepository mockObdRepo;
  late MockBluetoothRepository mockBtRepo;

  setUp(() {
    mockObdRepo = MockObdRepository();
    mockBtRepo = MockBluetoothRepository();
  });

  group('ClearDtc', () {
    test('delegates to repository and returns success', () async {
      when(
        () => mockObdRepo.clearDtcs(),
      ).thenAnswer((_) async => const Right(null));

      final usecase = ClearDtc(mockObdRepo);
      final result = await usecase.call();

      expect(result.isRight(), true);
      verify(() => mockObdRepo.clearDtcs()).called(1);
    });

    test('returns failure when repository fails', () async {
      when(
        () => mockObdRepo.clearDtcs(),
      ).thenAnswer((_) async => const Left(ObdFailure(message: 'timeout')));

      final usecase = ClearDtc(mockObdRepo);
      final result = await usecase.call();

      expect(result.isLeft(), true);
    });
  });

  group('ConnectObd', () {
    test('delegates to bluetooth repository with correct address', () async {
      when(
        () => mockBtRepo.connect('AA:BB:CC:DD:EE:FF'),
      ).thenAnswer((_) async => const Right(null));

      final usecase = ConnectObd(mockBtRepo);
      final result = await usecase.call('AA:BB:CC:DD:EE:FF');

      expect(result.isRight(), true);
      verify(() => mockBtRepo.connect('AA:BB:CC:DD:EE:FF')).called(1);
    });

    test('returns failure on connection error', () async {
      when(() => mockBtRepo.connect(any())).thenAnswer(
        (_) async => const Left(BluetoothFailure(message: 'no device')),
      );

      final usecase = ConnectObd(mockBtRepo);
      final result = await usecase.call('invalid');

      expect(result.isLeft(), true);
    });
  });

  group('DisconnectObd', () {
    test('delegates to bluetooth repository', () async {
      when(
        () => mockBtRepo.disconnect(),
      ).thenAnswer((_) async => const Right(null));

      final usecase = DisconnectObd(mockBtRepo);
      final result = await usecase.call();

      expect(result.isRight(), true);
      verify(() => mockBtRepo.disconnect()).called(1);
    });

    test('returns failure on disconnect error', () async {
      when(() => mockBtRepo.disconnect()).thenAnswer(
        (_) async => const Left(BluetoothFailure(message: 'not connected')),
      );

      final usecase = DisconnectObd(mockBtRepo);
      final result = await usecase.call();

      expect(result.isLeft(), true);
    });
  });

  group('DiscoverDevices', () {
    test('returns list of discovered devices', () async {
      final devices = [
        (name: 'OBD-II Adapter', address: 'AA:BB:CC:DD:EE:FF'),
        (name: 'iCar Pro', address: '11:22:33:44:55:66'),
      ];
      when(
        () => mockBtRepo.discoverDevices(),
      ).thenAnswer((_) async => Right(devices));

      final usecase = DiscoverDevices(mockBtRepo);
      final result = await usecase.call();

      expect(result.isRight(), true);
      result.fold((_) {}, (list) => expect(list.length, 2));
    });

    test('returns failure when discovery fails', () async {
      when(() => mockBtRepo.discoverDevices()).thenAnswer(
        (_) async => const Left(BluetoothFailure(message: 'BT off')),
      );

      final usecase = DiscoverDevices(mockBtRepo);
      final result = await usecase.call();

      expect(result.isLeft(), true);
    });
  });

  group('ReadDtc', () {
    test('returns list of DTCs', () async {
      final dtcs = [
        const Dtc(
          code: 'P0133',
          category: DtcCategory.powertrain,
          description: 'O2 Sensor Slow Response',
        ),
      ];
      when(
        () => mockObdRepo.readStoredDtcs(),
      ).thenAnswer((_) async => Right(dtcs));

      final usecase = ReadDtc(mockObdRepo);
      final result = await usecase.call();

      expect(result.isRight(), true);
      result.fold((_) {}, (list) {
        expect(list.length, 1);
        expect(list.first.code, 'P0133');
      });
    });

    test('returns empty list when no DTCs', () async {
      when(
        () => mockObdRepo.readStoredDtcs(),
      ).thenAnswer((_) async => const Right([]));

      final usecase = ReadDtc(mockObdRepo);
      final result = await usecase.call();

      result.fold((_) {}, (list) => expect(list, isEmpty));
    });

    test('returns failure on communication error', () async {
      when(
        () => mockObdRepo.readStoredDtcs(),
      ).thenAnswer((_) async => const Left(ObdFailure(message: 'timeout')));

      final usecase = ReadDtc(mockObdRepo);
      final result = await usecase.call();

      expect(result.isLeft(), true);
    });
  });

  group('ReadPendingDtc', () {
    test('returns pending DTCs', () async {
      final dtcs = [
        const Dtc(
          code: 'P0420',
          category: DtcCategory.powertrain,
          status: DtcStatus.pending,
        ),
      ];
      when(
        () => mockObdRepo.readPendingDtcs(),
      ).thenAnswer((_) async => Right(dtcs));

      final usecase = ReadPendingDtc(mockObdRepo);
      final result = await usecase.call();

      expect(result.isRight(), true);
      result.fold((_) {}, (list) {
        expect(list.first.status, DtcStatus.pending);
      });
    });

    test('returns failure on error', () async {
      when(
        () => mockObdRepo.readPendingDtcs(),
      ).thenAnswer((_) async => const Left(ObdFailure(message: 'err')));

      final usecase = ReadPendingDtc(mockObdRepo);
      final result = await usecase.call();

      expect(result.isLeft(), true);
    });
  });
}
