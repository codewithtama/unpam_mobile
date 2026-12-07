import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/core/widgets/pastel_card_tone.dart';
import 'package:unpam_mobile/features/academic/domain/models/student_biodata_model.dart';
import 'package:unpam_mobile/features/academic/presentation/widgets/student_id_card_sheet.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

void main() {
  testWidgets(
    'StudentKtmCard does not duplicate S1 when namaProgramStudi already contains S1',
    (tester) async {
      final biodata = StudentBiodata(
        nim: '241011750041',
        namaMahasiswa: 'DIMAS ALFA PRATAMA',
        programStudi: StudentProgramStudi(
          idProdi: '57201',
          namaProdi: 'SISTEM INFORMASI S1',
          jenjangPendidikan: StudentJenjangPendidikan(
            idJenjangPendidikan: '1',
            namaJenjangPendidikan: 'Strata 1',
            singkatanJenjangPendidikan: 'S-1',
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: StudentKtmCard(biodata: biodata),
              ),
            ),
          ),
        ),
      );

      expect(find.text('SISTEM INFORMASI S1'), findsOneWidget);
      expect(find.text('SISTEM INFORMASI S1 S-1'), findsNothing);
    },
  );

  testWidgets(
    'PastelCardTone returns distinct tones across card indices',
    (tester) async {
      late PastelCardTone tone0;
      late PastelCardTone tone1;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Builder(
            builder: (ctx) {
              tone0 = PastelCardTone.of(ctx, 0);
              tone1 = PastelCardTone.of(ctx, 1);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(tone0.background, isNot(equals(tone1.background)));
      expect(tone0.accent, isNot(equals(tone1.accent)));
    },
  );
}
