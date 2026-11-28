import 'package:flutter/material.dart';

/// Definisi bahasa pemrograman yang didukung di Code Playground Ultra
/// menggunakan ID resmi Judge0 CE (`https://ce.judge0.com/languages`)
/// serta mode WebView Live Preview offline untuk HTML/CSS/JS.
class PlaygroundLanguage {
  final String id;
  final int judge0Id;
  final String label;
  final String fileName;
  final String rendererLangId;
  final String starterCode;
  final bool isWebPreview;

  const PlaygroundLanguage({
    required this.id,
    required this.judge0Id,
    required this.label,
    required this.fileName,
    required this.rendererLangId,
    required this.starterCode,
    this.isWebPreview = false,
  });

  static const List<PlaygroundLanguage> presets = [
    PlaygroundLanguage(
      id: 'python',
      judge0Id: 109,
      label: 'Python',
      fileName: 'main.py',
      rendererLangId: 'python',
      starterCode: '''nama = "Mahasiswa UNPAM"
nilai = [85, 90, 95]
rata_rata = sum(nilai) / len(nilai)
print(f"Halo, {nama}!")
print(f"Rata-rata nilai: {rata_rata:.1f}")
''',
    ),
    PlaygroundLanguage(
      id: 'cpp',
      judge0Id: 105,
      label: 'C++',
      fileName: 'main.cpp',
      rendererLangId: 'cpp',
      starterCode: '''#include <iostream>
using namespace std;

int main() {
    cout << "Halo dari C++ 14 di The PAMs!" << endl;
    return 0;
}
''',
    ),
    PlaygroundLanguage(
      id: 'c',
      judge0Id: 103,
      label: 'C',
      fileName: 'main.c',
      rendererLangId: 'cpp',
      starterCode: '''#include <stdio.h>

int main() {
    printf("Halo dari Bahasa C!\\n");
    return 0;
}
''',
    ),
    PlaygroundLanguage(
      id: 'java',
      judge0Id: 62,
      label: 'Java',
      fileName: 'Main.java',
      rendererLangId: 'java',
      starterCode: '''public class Main {
    public static void main(String[] args) {
        System.out.println("Halo dari Java UNPAM!");
    }
}
''',
    ),
    PlaygroundLanguage(
      id: 'javascript',
      judge0Id: 102,
      label: 'JS',
      fileName: 'index.js',
      rendererLangId: 'javascript',
      starterCode: '''const kampus = "Universitas Pamulang";
console.log(`Halo dari \${kampus}!`);
''',
    ),
    PlaygroundLanguage(
      id: 'typescript',
      judge0Id: 101,
      label: 'TS',
      fileName: 'index.ts',
      rendererLangId: 'javascript',
      starterCode: '''interface Mahasiswa {
  nim: string;
  nama: string;
  ipk: number;
}

const mhs: Mahasiswa = { nim: "241011750041", nama: "Budi", ipk: 3.82 };
console.log(`\${mhs.nama} (\${mhs.nim}) - IPK: \${mhs.ipk}`);
''',
    ),
    PlaygroundLanguage(
      id: 'php',
      judge0Id: 98,
      label: 'PHP',
      fileName: 'index.php',
      rendererLangId: 'php',
      starterCode: '''<?php
\$nama = "Mahasiswa SI";
echo "Halo, \$nama!\\n";
''',
    ),
    PlaygroundLanguage(
      id: 'dart',
      judge0Id: 90,
      label: 'Dart',
      fileName: 'main.dart',
      rendererLangId: 'dart',
      starterCode: '''void main() {
  print('Halo dari Dart & Flutter!');
}
''',
    ),
    PlaygroundLanguage(
      id: 'go',
      judge0Id: 107,
      label: 'Go',
      fileName: 'main.go',
      rendererLangId: 'cpp',
      starterCode: '''package main

import "fmt"

func main() {
    fmt.Println("Halo dari Go 1.23 di The PAMs!")
}
''',
    ),
    PlaygroundLanguage(
      id: 'rust',
      judge0Id: 108,
      label: 'Rust',
      fileName: 'main.rs',
      rendererLangId: 'cpp',
      starterCode: '''fn main() {
    let kampus = "UNPAM";
    println!("Halo dari Rust 1.85, {}!", kampus);
}
''',
    ),
    PlaygroundLanguage(
      id: 'kotlin',
      judge0Id: 111,
      label: 'Kotlin',
      fileName: 'Main.kt',
      rendererLangId: 'java',
      starterCode: '''fun main() {
    val angka = listOf(10, 20, 30)
    println("Halo Kotlin 2.1! Total = \${angka.sum()}")
}
''',
    ),
    PlaygroundLanguage(
      id: 'csharp',
      judge0Id: 51,
      label: 'C#',
      fileName: 'Program.cs',
      rendererLangId: 'java',
      starterCode: '''using System;

class Program {
    static void Main() {
        Console.WriteLine("Halo dari C# di The PAMs!");
    }
}
''',
    ),
    PlaygroundLanguage(
      id: 'bash',
      judge0Id: 46,
      label: 'Bash',
      fileName: 'script.sh',
      rendererLangId: 'plaintext',
      starterCode: '''#!/bin/bash
echo "Halo dari Bash Shell!"
for i in 1 2 3; do
  echo "Baris ke-\$i"
done
''',
    ),
    PlaygroundLanguage(
      id: 'sql',
      judge0Id: 82,
      label: 'SQL',
      fileName: 'query.sql',
      rendererLangId: 'sql',
      starterCode: '''.headers on
CREATE TABLE mahasiswa (nim TEXT, nama TEXT, ipk REAL);
INSERT INTO mahasiswa VALUES ('241011750041', 'Budi Santoso', 3.78);
INSERT INTO mahasiswa VALUES ('241011750042', 'Siti Rahma', 3.85);
INSERT INTO mahasiswa VALUES ('241011750043', 'Andi Pratama', 3.62);
SELECT nim, nama, ipk FROM mahasiswa ORDER BY ipk DESC;
''',
    ),
    PlaygroundLanguage(
      id: 'html',
      judge0Id: 0,
      label: 'HTML',
      fileName: 'index.html',
      rendererLangId: 'html',
      isWebPreview: true,
      starterCode: '''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <style>
    body { font-family: sans-serif; background: #f4f6fa; padding: 20px; color: #0f172a; }
    .card { background: #fff; border: 1px solid #e6ecf5; border-radius: 16px; padding: 18px; box-shadow: 0 4px 12px rgba(15,23,42,.06); }
    button { background: #355ceb; color: #fff; border: none; padding: 10px 16px; border-radius: 10px; font-weight: 700; cursor: pointer; }
  </style>
</head>
<body>
  <div class="card">
    <h2>Halo dari Web Sandbox!</h2>
    <p id="msg">Klik tombol di bawah untuk tes JavaScript.</p>
    <button onclick="hitung()">Klik Saya</button>
  </div>
  <script>
    let count = 0;
    function hitung() {
      count++;
      document.getElementById('msg').textContent = 'Tombol diklik ' + count + ' kali!';
      console.log('Klik ke-' + count);
    }
  </script>
</body>
</html>
''',
    ),
  ];

  static PlaygroundLanguage byId(String id) {
    for (final lang in presets) {
      if (lang.id == id) return lang;
    }
    return presets.first;
  }

  /// Mendeteksi bahasa otomatis dari ekstensi nama file saat Import File.
  static PlaygroundLanguage? fromFileName(String fileName) {
    final lower = fileName.trim().toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot == -1) return null;
    final ext = lower.substring(dot + 1);
    return switch (ext) {
      'py' => byId('python'),
      'cpp' || 'cc' || 'cxx' || 'hpp' => byId('cpp'),
      'c' || 'h' => byId('c'),
      'java' => byId('java'),
      'js' || 'mjs' || 'cjs' => byId('javascript'),
      'ts' || 'tsx' => byId('typescript'),
      'php' => byId('php'),
      'dart' => byId('dart'),
      'go' => byId('go'),
      'rs' => byId('rust'),
      'kt' || 'kts' => byId('kotlin'),
      'cs' => byId('csharp'),
      'sh' || 'bash' => byId('bash'),
      'sql' => byId('sql'),
      'html' || 'htm' => byId('html'),
      _ => null,
    };
  }
}

/// 4 Tema Editor Pro untuk Code Playground Ultra.
class EditorThemePreset {
  final String id;
  final String name;
  final Color background;
  final Color chromeBackground;
  final Color border;
  final Color text;
  final Color gutterText;
  final Color symbolBg;
  final Color keyword;
  final Color string;
  final Color number;
  final Color comment;
  final Color tag;

  const EditorThemePreset({
    required this.id,
    required this.name,
    required this.background,
    required this.chromeBackground,
    required this.border,
    required this.text,
    required this.gutterText,
    required this.symbolBg,
    required this.keyword,
    required this.string,
    required this.number,
    required this.comment,
    required this.tag,
  });

  static const EditorThemePreset githubDark = EditorThemePreset(
    id: 'github_dark',
    name: 'GitHub Dark',
    background: Color(0xFF0F172A),
    chromeBackground: Color(0xFF162033),
    border: Color(0xFF22314E),
    text: Color(0xFFF8FAFC),
    gutterText: Color(0xFF475569),
    symbolBg: Color(0xFF1E293B),
    keyword: Color(0xFFC084FC),
    string: Color(0xFF86EFAC),
    number: Color(0xFFFDBA74),
    comment: Color(0xFF64748B),
    tag: Color(0xFF38BDF8),
  );

  static const EditorThemePreset dracula = EditorThemePreset(
    id: 'dracula',
    name: 'Dracula',
    background: Color(0xFF282A36),
    chromeBackground: Color(0xFF21222C),
    border: Color(0xFF44475A),
    text: Color(0xFFF8F8F2),
    gutterText: Color(0xFF6272A4),
    symbolBg: Color(0xFF343746),
    keyword: Color(0xFFFF79C6),
    string: Color(0xFFF1FA8C),
    number: Color(0xFFBD93F9),
    comment: Color(0xFF6272A4),
    tag: Color(0xFF8BE9FD),
  );

  static const EditorThemePreset monokai = EditorThemePreset(
    id: 'monokai',
    name: 'Monokai',
    background: Color(0xFF1E1F1C),
    chromeBackground: Color(0xFF272822),
    border: Color(0xFF3E3D32),
    text: Color(0xFFF8F8F2),
    gutterText: Color(0xFF75715E),
    symbolBg: Color(0xFF34352E),
    keyword: Color(0xFFF92672),
    string: Color(0xFFE6DB74),
    number: Color(0xFFAE81FF),
    comment: Color(0xFF75715E),
    tag: Color(0xFF66D9EF),
  );

  static const EditorThemePreset solarizedLight = EditorThemePreset(
    id: 'solarized_light',
    name: 'Solarized Light',
    background: Color(0xFFFDF6E3),
    chromeBackground: Color(0xFFEEE8D5),
    border: Color(0xFFD9D0B8),
    text: Color(0xFF073642),
    gutterText: Color(0xFF93A1A1),
    symbolBg: Color(0xFFE5DEC9),
    keyword: Color(0xFF268BD2),
    string: Color(0xFF2AA198),
    number: Color(0xFFD33682),
    comment: Color(0xFF93A1A1),
    tag: Color(0xFFB58900),
  );

  static const List<EditorThemePreset> all = [
    githubDark,
    dracula,
    monokai,
    solarizedLight,
  ];

  static EditorThemePreset byId(String? id) {
    for (final preset in all) {
      if (preset.id == id) return preset;
    }
    return githubDark;
  }
}

/// Riwayat eksekusi kode dalam sesi aktif.
class CodeRunHistoryEntry {
  final String languageId;
  final String code;
  final CodeExecutionResult result;
  final DateTime executedAt;

  const CodeRunHistoryEntry({
    required this.languageId,
    required this.code,
    required this.result,
    required this.executedAt,
  });
}

/// Utilitas Auto-Format / rapikan indentasi untuk kode C-family, Python, dan SQL.
class CodeFormatterUtils {
  CodeFormatterUtils._();

  static String autoIndent(String source, {required String languageId}) {
    final normalized = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawLines = normalized.split('\n');

    // Python / Bash / SQL: bersihkan trailing spaces & tab -> 4 spasi tanpa merusak indentasi blok.
    if (languageId == 'python' || languageId == 'bash' || languageId == 'sql') {
      return rawLines
          .map((l) => l.replaceAll('\t', '    ').trimRight())
          .join('\n')
          .trimRight();
    }

    // Bahasa berbasis kurung kurawal { ... }
    var indent = 0;
    final out = <String>[];
    for (final raw in rawLines) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        out.add('');
        continue;
      }
      if (trimmed.startsWith('}') || trimmed.startsWith(']') || trimmed.startsWith(')')) {
        indent = (indent - 1).clamp(0, 20);
      }
      out.add('${'    ' * indent}$trimmed');
      final opens = '{'.allMatches(trimmed).length;
      final closes = '}'.allMatches(trimmed).length;
      final net = opens - closes;
      if (net > 0) {
        indent = (indent + net).clamp(0, 20);
      } else if (net < 0 && !trimmed.startsWith('}')) {
        indent = (indent + net).clamp(0, 20);
      }
    }
    return out.join('\n').trimRight();
  }
}

/// Template praktikum cepat per bahasa.
class PlaygroundTemplate {
  final String title;
  final String subtitle;
  final String languageId;
  final String code;

  const PlaygroundTemplate({
    required this.title,
    required this.subtitle,
    required this.languageId,
    required this.code,
  });

  static const List<PlaygroundTemplate> all = [
    PlaygroundTemplate(
      title: 'Python — Hitung Grade Nilai',
      subtitle: 'Fungsi, list comprehension, & percabangan',
      languageId: 'python',
      code: '''def tentukan_grade(nilai):
    if nilai >= 85: return "A"
    if nilai >= 75: return "B"
    if nilai >= 65: return "C"
    return "D"

daftar = [("Budi", 88), ("Siti", 79), ("Rina", 92)]
for nama, skor in daftar:
    print(f"{nama:8} | Skor: {skor} | Grade: {tentukan_grade(skor)}")
''',
    ),
    PlaygroundTemplate(
      title: 'C++ — Bubble Sort Array',
      subtitle: 'Algoritma pengurutan klasik',
      languageId: 'cpp',
      code: '''#include <iostream>
#include <vector>
using namespace std;

int main() {
    vector<int> data = {42, 17, 93, 8, 55};
    for (size_t i = 0; i < data.size(); i++) {
        for (size_t j = 0; j + 1 < data.size() - i; j++) {
            if (data[j] > data[j + 1]) swap(data[j], data[j + 1]);
        }
    }
    cout << "Hasil urut: ";
    for (int x : data) cout << x << " ";
    cout << endl;
    return 0;
}
''',
    ),
    PlaygroundTemplate(
      title: 'Java — Class & OOP Mahasiswa',
      subtitle: 'Constructor, method, dan array objek',
      languageId: 'java',
      code: '''public class Main {
    static class Mahasiswa {
        String nama;
        double ipk;
        Mahasiswa(String nama, double ipk) {
            this.nama = nama;
            this.ipk = ipk;
        }
        String predikat() {
            return ipk >= 3.51 ? "Cum Laude" : "Sangat Memuaskan";
        }
    }

    public static void main(String[] args) {
        Mahasiswa m = new Mahasiswa("Dimas", 3.77);
        System.out.println(m.nama + " -> " + m.ipk + " (" + m.predikat() + ")");
    }
}
''',
    ),
    PlaygroundTemplate(
      title: 'Go — Goroutine & Channel',
      subtitle: 'Konkurensi cepat di Go 1.23',
      languageId: 'go',
      code: '''package main

import "fmt"

func main() {
    ch := make(chan string, 2)
    go func() { ch <- "Tugas Selesai #1" }()
    go func() { ch <- "Tugas Selesai #2" }()
    fmt.Println(<-ch)
    fmt.Println(<-ch)
}
''',
    ),
    PlaygroundTemplate(
      title: 'SQL — JOIN & GROUP BY',
      subtitle: 'Relasi 2 tabel & agregasi nilai',
      languageId: 'sql',
      code: '''.headers on
CREATE TABLE prodi (id INTEGER, nama_prodi TEXT);
CREATE TABLE mhs (nim TEXT, nama TEXT, prodi_id INTEGER, ipk REAL);
INSERT INTO prodi VALUES (1, 'Sistem Informasi'), (2, 'Teknik Informatika');
INSERT INTO mhs VALUES ('001', 'Budi', 1, 3.80), ('002', 'Siti', 1, 3.90), ('003', 'Andi', 2, 3.65);
SELECT p.nama_prodi, COUNT(m.nim) AS jumlah, ROUND(AVG(m.ipk), 2) AS rata_ipk
FROM mhs m JOIN prodi p ON m.prodi_id = p.id
GROUP BY p.nama_prodi;
''',
    ),
    PlaygroundTemplate(
      title: 'HTML — Kalkulator Diskon Interaktif',
      subtitle: 'Form CSS modern + event JavaScript',
      languageId: 'html',
      code: '''<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8" />
  <style>
    body { font-family: sans-serif; background: #0b1120; color: #f8fafc; padding: 20px; }
    .box { background: #131d31; border: 1px solid #22314e; border-radius: 16px; padding: 16px; }
    input { width: 100%; box-sizing: border-box; padding: 10px; margin: 6px 0 12px; border-radius: 10px; border: 1px solid #334155; background: #1a2740; color: #fff; }
    button { width: 100%; background: #4e7bff; color: #fff; border: none; padding: 11px; border-radius: 10px; font-weight: 700; }
    .hasil { margin-top: 12px; font-size: 16px; font-weight: 700; color: #4ade80; }
  </style>
</head>
<body>
  <div class="box">
    <h3>Kalkulator Diskon</h3>
    <label>Harga (Rp)</label>
    <input id="harga" type="number" value="150000" />
    <label>Diskon (%)</label>
    <input id="diskon" type="number" value="20" />
    <button onclick="kalkulasi()">Hitung Total</button>
    <div class="hasil" id="out">Total: Rp 120.000</div>
  </div>
  <script>
    function kalkulasi() {
      const h = Number(document.getElementById('harga').value) || 0;
      const d = Number(document.getElementById('diskon').value) || 0;
      const total = Math.max(0, h - (h * d / 100));
      document.getElementById('out').textContent = 'Total: Rp ' + total.toLocaleString('id-ID');
      console.log('Total bayar:', total);
    }
  </script>
</body>
</html>
''',
    ),
  ];
}

/// File kode tersimpan secara lokal di perangkat ("Kode Saya").
class SavedCodeSnippet {
  final String id;
  final String title;
  final String languageId;
  final String code;
  final DateTime updatedAt;

  const SavedCodeSnippet({
    required this.id,
    required this.title,
    required this.languageId,
    required this.code,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'languageId': languageId,
        'code': code,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory SavedCodeSnippet.fromJson(Map<String, dynamic> json) {
    return SavedCodeSnippet(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Tanpa Judul').toString(),
      languageId: (json['languageId'] ?? 'python').toString(),
      code: (json['code'] ?? '').toString(),
      updatedAt:
          DateTime.tryParse((json['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Hasil parsing tabel dari output SQLite (`col1|col2\nval1|val2`).
class SqlTableData {
  final List<String> columns;
  final List<List<String>> rows;

  const SqlTableData({required this.columns, required this.rows});
}

class SqlTableParser {
  SqlTableParser._();

  static SqlTableData? tryParse(String rawOutput) {
    final lines = rawOutput
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.length < 2) return null;
    if (!lines.first.contains('|')) return null;

    final cols = lines.first.split('|').map((c) => c.trim()).toList();
    if (cols.length < 2) return null;

    final rows = <List<String>>[];
    for (final line in lines.skip(1)) {
      if (!line.contains('|')) continue;
      final cells = line.split('|').map((c) => c.trim()).toList();
      if (cells.length == cols.length) {
        rows.add(cells);
      }
    }
    if (rows.isEmpty) return null;
    return SqlTableData(columns: cols, rows: rows);
  }
}

/// Hasil eksekusi kode dari Judge0 CE API.
class CodeExecutionResult {
  final String stdout;
  final String stderr;
  final String compileOutput;
  final String statusDescription;
  final int statusId;
  final String? timeSeconds;
  final int? memoryKb;

  const CodeExecutionResult({
    required this.stdout,
    required this.stderr,
    required this.compileOutput,
    required this.statusDescription,
    required this.statusId,
    this.timeSeconds,
    this.memoryKb,
  });

  /// Status ID 3 di Judge0 CE menandakan `Accepted` (berhasil tanpa error).
  bool get isSuccess => statusId == 3 && stderr.isEmpty && compileOutput.isEmpty;

  bool get hasError => !isSuccess;

  String get combinedOutput {
    final parts = <String>[];
    if (stdout.trim().isNotEmpty) parts.add(stdout.trimRight());
    if (compileOutput.trim().isNotEmpty) parts.add(compileOutput.trimRight());
    if (stderr.trim().isNotEmpty) parts.add(stderr.trimRight());
    return parts.join('\n\n');
  }

  String get formattedMetrics {
    final items = <String>[];
    if (timeSeconds != null && timeSeconds!.isNotEmpty) {
      final sec = double.tryParse(timeSeconds!);
      if (sec != null) {
        items.add(
          sec < 1.0 ? '${(sec * 1000).round()} ms' : '${sec.toStringAsFixed(2)} dtk',
        );
      }
    }
    if (memoryKb != null && memoryKb! > 0) {
      final mb = memoryKb! / 1024.0;
      items.add('${mb.toStringAsFixed(1)} MB');
    }
    return items.join(' • ');
  }

  factory CodeExecutionResult.fromJudge0Json(Map<String, dynamic> json) {
    final status = json['status'] is Map
        ? Map<String, dynamic>.from(json['status'] as Map)
        : const <String, dynamic>{};
    return CodeExecutionResult(
      stdout: (json['stdout'] ?? '').toString(),
      stderr: (json['stderr'] ?? json['message'] ?? '').toString(),
      compileOutput: (json['compile_output'] ?? '').toString(),
      statusDescription: (status['description'] ?? 'Selesai').toString(),
      statusId: (status['id'] as num?)?.toInt() ?? 0,
      timeSeconds: json['time']?.toString(),
      memoryKb: (json['memory'] as num?)?.toInt(),
    );
  }
}
