import 'package:flutter_test/flutter_test.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import 'package:unpam_mobile/features/updater/data/update_checker_service.dart';

class _FakeShorebirdUpdater implements ShorebirdUpdater {
  _FakeShorebirdUpdater({
    required this.available,
    required this.status,
    this.throwOnUpdate = false,
  });

  final bool available;
  final UpdateStatus status;
  final bool throwOnUpdate;
  bool updateCalled = false;

  @override
  bool get isAvailable => available;

  @override
  Future<UpdateStatus> checkForUpdate({UpdateTrack? track}) async => status;

  @override
  Future<void> update({UpdateTrack? track}) async {
    updateCalled = true;
    if (throwOnUpdate) {
      throw const UpdateException(
        message: 'Simulated failure',
        reason: UpdateFailureReason.downloadFailed,
      );
    }
  }

  @override
  Future<Patch?> readCurrentPatch() async =>
      available ? const Patch(number: 3) : null;

  @override
  Future<Patch?> readNextPatch() async => null;
}

void main() {
  test('checkAndApplyCodePushPatch mengembalikan unavailable di build non-Shorebird', () async {
    final service = UpdateCheckerService(
      shorebirdUpdater: _FakeShorebirdUpdater(
        available: false,
        status: UpdateStatus.unavailable,
      ),
    );
    expect(await service.checkAndApplyCodePushPatch(), CodePushResult.unavailable);
    expect(await service.readCurrentPatchNumber(), isNull);
  });

  test('checkAndApplyCodePushPatch mengunduh patch saat outdated', () async {
    final fake = _FakeShorebirdUpdater(
      available: true,
      status: UpdateStatus.outdated,
    );
    final service = UpdateCheckerService(shorebirdUpdater: fake);

    final res = await service.checkAndApplyCodePushPatch();
    expect(fake.updateCalled, isTrue);
    expect(res, CodePushResult.patchDownloadedRestartRequired);
    expect(await service.readCurrentPatchNumber(), 3);
  });

  test('checkAndApplyCodePushPatch menangani restartRequired dan error dengan aman', () async {
    final restartService = UpdateCheckerService(
      shorebirdUpdater: _FakeShorebirdUpdater(
        available: true,
        status: UpdateStatus.restartRequired,
      ),
    );
    expect(
      await restartService.checkAndApplyCodePushPatch(),
      CodePushResult.restartRequired,
    );

    final failService = UpdateCheckerService(
      shorebirdUpdater: _FakeShorebirdUpdater(
        available: true,
        status: UpdateStatus.outdated,
        throwOnUpdate: true,
      ),
    );
    expect(await failService.checkAndApplyCodePushPatch(), CodePushResult.failed);
  });
}
