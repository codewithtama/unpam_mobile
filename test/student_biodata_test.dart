import 'package:flutter_test/flutter_test.dart';
import 'package:unpam_mobile/features/academic/domain/models/student_biodata_model.dart';

void main() {
  group('StudentBiodata completeness & new fields', () {
    test('JWT fallback biodata ditandai belum lengkap (isDetailComplete == false)', () {
      final fallback = StudentBiodata(
        nim: '241011750041',
        namaMahasiswa: 'DIMAS ALFA PRATAMA',
        alamatEmail: 'dimas@example.com',
      );
      expect(fallback.isDetailComplete, isFalse);
      expect(fallback.jenisKelaminLabel, '-');
      expect(fallback.agamaLabel, '-');
      expect(fallback.primaryParentPhone, isNull);
    });

    test('API biodata lengkap memetakan nama ibu kandung, jenis kelamin, agama, dan telepon ortu', () {
      final bio = StudentBiodata.fromJson({
        'nim': '241011750041',
        'nama_mahasiswa': 'DIMAS ALFA PRATAMA',
        'nama_ibu_kandung': 'TENTREM RAHAYU',
        'nama_orang_tua': 'SUPARMIN',
        'no_telepon_orang_tua': '087818383374',
        'id_jenis_kelamin': 'L',
        'id_agama': '1',
      });
      expect(bio.isDetailComplete, isTrue);
      expect(bio.namaIbuKandung, 'TENTREM RAHAYU');
      expect(bio.jenisKelaminLabel, 'Laki-laki');
      expect(bio.agamaLabel, 'Islam');
      expect(bio.primaryParentPhone, '087818383374');
    });
  });
}
