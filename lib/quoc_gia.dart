import 'cau_hinh.dart';

/// Tên các nước nói một tiếng, vd "Tây Ban Nha, Argentina, Mexico".
String nuocNoi(String tieng) => [for (final q in kQuocGia.values) if (q.tieng == tieng) q.ten].join(', ');

/// "Tiếng Việt" → "Tiếng Việt (Việt Nam)".
Map<String, String> get kDichKemNuoc => {for (final e in kNgonNguDich.entries) e.key: nuocNoi(e.key).isEmpty ? e.value : '${e.value} (${nuocNoi(e.key)})'};

const Map<String, ({String ten, String tieng})> kQuocGia = {
  'VN': (ten: 'Việt Nam', tieng: 'vi'),
  'SA': (ten: 'Ả Rập Xê Út', tieng: 'ar'),
  'AE': (ten: 'Các Tiểu vương quốc Ả Rập', tieng: 'ar'),
  'IN': (ten: 'Ấn Độ', tieng: 'hi'),
  'GB': (ten: 'Anh', tieng: 'en'),
  'AR': (ten: 'Argentina', tieng: 'es'),
  'PL': (ten: 'Ba Lan', tieng: 'pl'),
  'BE': (ten: 'Bỉ', tieng: 'nl'),
  'PT': (ten: 'Bồ Đào Nha', tieng: 'pt'),
  'BR': (ten: 'Brazil', tieng: 'pt'),
  'CA': (ten: 'Canada', tieng: 'en'),
  'DE': (ten: 'Đức', tieng: 'de'),
  'NL': (ten: 'Hà Lan', tieng: 'nl'),
  'KR': (ten: 'Hàn Quốc', tieng: 'ko'),
  'US': (ten: 'Hoa Kỳ', tieng: 'en'),
  'ID': (ten: 'Indonesia', tieng: 'id'),
  'MY': (ten: 'Malaysia', tieng: 'ms'),
  'MX': (ten: 'Mexico', tieng: 'es'),
  'RU': (ten: 'Nga', tieng: 'ru'),
  'JP': (ten: 'Nhật Bản', tieng: 'ja'),
  'FR': (ten: 'Pháp', tieng: 'fr'),
  'PH': (ten: 'Philippines', tieng: 'tl'),
  'SG': (ten: 'Singapore', tieng: 'en'),
  'ES': (ten: 'Tây Ban Nha', tieng: 'es'),
  'TH': (ten: 'Thái Lan', tieng: 'th'),
  'TR': (ten: 'Thổ Nhĩ Kỳ', tieng: 'tr'),
  'CN': (ten: 'Trung Quốc', tieng: 'zh'),
  'AU': (ten: 'Úc', tieng: 'en'),
  'UA': (ten: 'Ukraina', tieng: 'uk'),
  'IT': (ten: 'Ý', tieng: 'it'),
};
