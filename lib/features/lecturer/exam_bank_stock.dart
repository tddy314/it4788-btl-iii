/// Stock is advisory: the server still makes the final selection atomically.
/// Only reject shortages that are certain without assuming its rounding rule.
String? examStockShortage(
  Map<String, dynamic> stock,
  int count,
  List<double> percentages,
) {
  final total = stock['total_questions'];
  if (total is int && total >= 0 && count > total) {
    return 'Ngân hàng chỉ có $total câu. Hãy giảm số câu hỏi.';
  }
  final statistic = stock['statistic'];
  if (statistic is! Map) return null;
  const keys = [
    'easy_count',
    'medium_count',
    'hard_count',
    'unclassified_count',
  ];
  const labels = ['dễ', 'trung bình', 'khó', 'chưa phân loại'];
  for (var i = 0; i < keys.length; i++) {
    final available = statistic[keys[i]];
    final minimum = (count * percentages[i] / 100 + 1e-9).floor();
    if (available is int && available >= 0 && minimum > available) {
      return 'Chỉ có $available câu ${labels[i]}, cần ít nhất $minimum câu. Hãy giảm số câu hoặc đổi tỷ lệ.';
    }
  }
  return null;
}

String examStockDescription(Map<String, dynamic> stock) {
  final statistic = stock['statistic'];
  final total = stock['total_questions'];
  final heading = total is int
      ? 'Ngân hàng có $total câu đã duyệt và chốt.'
      : '';
  if (statistic is! Map) return heading;
  const keys = [
    'easy_count',
    'medium_count',
    'hard_count',
    'unclassified_count',
  ];
  const labels = ['Dễ', 'Trung bình', 'Khó', 'Chưa phân loại'];
  return [
    heading,
    [
      for (var i = 0; i < keys.length; i++)
        if (statistic[keys[i]] is int) '${labels[i]}: ${statistic[keys[i]]}',
    ].join(' · '),
  ].where((s) => s.isNotEmpty).join('\n');
}
