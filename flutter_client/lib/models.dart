import 'api.dart';

const translations = <String, String>{
  'available': 'Свободен',
  'occupied': 'Занят',
  'cleaning': 'Уборка',
  'maintenance': 'Обслуживание',
  'out_of_service': 'Не используется',
  'pending': 'Ожидает',
  'confirmed': 'Подтверждено',
  'checked_in': 'Заселён',
  'checked_out': 'Выселен',
  'cancelled': 'Отменено',
  'no_show': 'Неявка',
  'paid': 'Оплачено',
  'failed': 'Ошибка',
  'refunded': 'Возвращено',
  'partially_refunded': 'Частичный возврат',
  'assigned': 'Назначено',
  'in_progress': 'В работе',
  'completed': 'Завершено',
  'checkout_cleaning': 'Уборка после выезда',
  'scheduled_cleaning': 'Плановая уборка',
  'inspection': 'Инспекция',
  'repair': 'Ремонт',
  'low': 'Низкий',
  'normal': 'Обычный',
  'high': 'Высокий',
  'urgent': 'Срочный',
  'cash': 'Наличные',
  'card': 'Карта',
  'transfer': 'Перевод',
  'super_admin': 'Супер-администратор',
  'admin': 'Администратор',
  'manager': 'Менеджер',
  'receptionist': 'Ресепшен',
  'housekeeping': 'Уборка',
  'accountant': 'Бухгалтер',
  'guest': 'Гость',
};
String tr(dynamic v) => translations['$v'] ?? (v?.toString() ?? '—');
String textOf(dynamic v) =>
    v == null || v.toString().isEmpty ? '—' : v.toString();
String guestName(dynamic v) {
  final g = objectOf(v);
  return '${g['first_name'] ?? ''} ${g['last_name'] ?? ''}'.trim();
}

String day([int offset = 0]) {
  final n = DateTime.now();
  final d = DateTime(n.year, n.month, n.day + offset);
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String money(dynamic v) {
  final match = RegExp(r'^(-?)(\d+)(?:\.(\d{1,2}))?$').firstMatch('$v');
  if (match == null) return '—';
  final digits = match[2]!;
  final groups = <String>[];
  for (var end = digits.length; end > 0;) {
    final start = end > 3 ? end - 3 : 0;
    groups.insert(0, digits.substring(start, end));
    end = start;
  }
  return '${match[1]}${groups.join(' ')}.${(match[3] ?? '').padRight(2, '0')} ₸';
}
