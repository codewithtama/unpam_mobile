class CampusInfoItem {
  final String id;
  final String judul;
  final String pesan;
  final String url;

  const CampusInfoItem({
    required this.id,
    required this.judul,
    required this.pesan,
    required this.url,
  });

  factory CampusInfoItem.fromJson(Map<String, dynamic> json) {
    return CampusInfoItem(
      id: (json['id_informasi'] ?? json['id'] ?? '').toString().trim(),
      judul: (json['judul'] ?? 'Informasi Kampus').toString().trim(),
      pesan: (json['pesan'] ?? '').toString().trim(),
      url: (json['url'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id_informasi': id,
        'judul': judul,
        'pesan': pesan,
        'url': url,
      };
}
