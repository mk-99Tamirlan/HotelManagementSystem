import 'dart:math';
import 'package:flutter/material.dart';
import 'api.dart';
import 'forms.dart';
import 'models.dart';

void notice(BuildContext c, Object error) {
  ScaffoldMessenger.of(c)
      .showSnackBar(SnackBar(content: Text(error.toString())));
}

Future<void> guarded(BuildContext c, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (c.mounted) notice(c, e);
  }
}

Future<bool> confirm(BuildContext c, String label) async =>
    await showDialog<bool>(
        context: c,
        builder: (ctx) => AlertDialog(
                title: Text(label),
                content: const Text('Подтвердите изменение данных на сервере.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Отмена')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Подтвердить'))
                ])) ??
    false;
Widget statusChip(dynamic s) => Chip(
    label: Text(tr(s), style: const TextStyle(fontSize: 12)),
    visualDensity: VisualDensity.compact);
Widget title(BuildContext c, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12, top: 8),
    child: Text(label,
        style: Theme.of(c)
            .textTheme
            .titleLarge
            ?.copyWith(fontWeight: FontWeight.w700)));
Widget info(String label, dynamic value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
          child: Text(label, style: const TextStyle(color: Colors.black54))),
      const SizedBox(width: 12),
      Expanded(
          child: Text(textOf(value),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600)))
    ]));
Widget panel(Widget child) => Card(
    color: Colors.white,
    elevation: 0,
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(18), child: child));
Widget errorBox(BuildContext c, Object? e, VoidCallback reload) => Center(
    child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, size: 36),
          const SizedBox(height: 10),
          Text('$e', textAlign: TextAlign.center),
          const SizedBox(height: 10),
          OutlinedButton.icon(
              onPressed: reload,
              icon: const Icon(Icons.refresh),
              label: const Text('Повторить'))
        ])));

class DataPane<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback) content;
  const DataPane({super.key, required this.load, required this.content});
  @override
  State<DataPane<T>> createState() => _DataPaneState<T>();
}

class _DataPaneState<T> extends State<DataPane<T>> {
  late Future<T> future;
  @override
  void initState() {
    super.initState();
    future = widget.load();
  }

  void reload() {
    if (mounted) setState(() => future = widget.load());
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<T>(
      future: future,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done)
          return const Center(child: CircularProgressIndicator());
        if (s.hasError) return errorBox(c, s.error, reload);
        return widget.content(c, s.data as T, reload);
      });
}

class RecordList extends StatefulWidget {
  final String title, searchHint;
  final Future<List<RowData>> Function() load;
  final Widget Function(BuildContext, RowData, VoidCallback) item;
  final Future<void> Function(BuildContext, VoidCallback)? add;
  final String Function(RowData)? searchText;
  const RecordList(
      {super.key,
      required this.title,
      required this.load,
      required this.item,
      this.add,
      this.searchText,
      this.searchHint = 'Поиск'});
  @override
  State<RecordList> createState() => _RecordListState();
}

class _RecordListState extends State<RecordList> {
  String query = '';
  @override
  Widget build(BuildContext c) => DataPane<List<RowData>>(
      load: widget.load,
      content: (c, rows, reload) {
        final visible = rows
            .where((r) => (widget.searchText?.call(r) ?? r.toString())
                .toLowerCase()
                .contains(query.toLowerCase()))
            .toList();
        return Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                        width: 270,
                        child: TextField(
                            decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search),
                                labelText: widget.searchHint),
                            onChanged: (v) => setState(() => query = v))),
                    Text('${visible.length} из ${rows.length}'),
                    IconButton(
                        tooltip: 'Обновить',
                        onPressed: reload,
                        icon: const Icon(Icons.refresh)),
                    if (widget.add != null)
                      FilledButton.icon(
                          onPressed: () =>
                              guarded(c, () => widget.add!(c, reload)),
                          icon: const Icon(Icons.add),
                          label: Text(widget.title))
                  ])),
          Expanded(
              child: visible.isEmpty
                  ? const Center(child: Text('Нет записей'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemCount: visible.length,
                      separatorBuilder: (_, i) => const SizedBox(height: 8),
                      itemBuilder: (c, i) =>
                          widget.item(c, visible[i], reload)))
        ]);
      });
}

class OverviewPage extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  const OverviewPage({super.key, required this.api, required this.user});
  @override
  Widget build(BuildContext c) => DataPane<RowData>(load: () async {
        final result = <String, dynamic>{'health': await api.get('health')};
        if (allowed(user, 'rooms.view'))
          result['rooms'] = await api.all('rooms');
        if (allowed(user, 'bookings.view'))
          result['bookings'] = await api.all('bookings');
        if (allowed(user, 'tasks.view'))
          result['tasks'] = await api.all('tasks');
        return result;
      }, content: (c, d, reload) {
        final rooms = rowsOf(d['rooms']),
            bookings = rowsOf(d['bookings']),
            tasks = rowsOf(d['tasks']);
        return ListView(padding: const EdgeInsets.all(20), children: [
          Text('Добро пожаловать, ${textOf(user['name'])}',
              style: Theme.of(c)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Оперативная информация из действующей базы гостиницы.'),
          const SizedBox(height: 20),
          panel(Row(children: [
            const Icon(Icons.check_circle_outline, color: Colors.green),
            const SizedBox(width: 10),
            Expanded(
                child: Text(
                    'API: ${objectOf(d['health'])['database'] == 'ok' ? 'база данных доступна' : 'проверьте состояние сервера'}')),
            IconButton(onPressed: reload, icon: const Icon(Icons.refresh))
          ])),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: [
            if (d.containsKey('rooms')) metric(c, 'Номеров', rooms.length),
            if (d.containsKey('rooms'))
              metric(c, 'Свободный статус',
                  rooms.where((r) => r['status'] == 'available').length),
            if (d.containsKey('bookings'))
              metric(c, 'Бронирований', bookings.length),
            if (d.containsKey('bookings'))
              metric(c, 'Заселено',
                  bookings.where((r) => r['status'] == 'checked_in').length),
            if (d.containsKey('tasks'))
              metric(c, 'Задач в работе',
                  tasks.where((r) => r['status'] == 'in_progress').length)
          ]),
          if (bookings.isNotEmpty) ...[
            title(c, 'Последние бронирования'),
            for (final b in bookings.take(5))
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: panel(ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          'Бронь №${b['id']} · номер ${textOf(objectOf(b['room'])['number'])}'),
                      subtitle: Text(
                          '${textOf(b['check_in'])} → ${textOf(b['check_out'])}'),
                      trailing: statusChip(b['status']))))
          ]
        ]);
      });
}

Widget metric(BuildContext c, String name, dynamic value) => SizedBox(
    width: 218,
    child:
        panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name, style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 8),
      Text(textOf(value),
          style: Theme.of(c)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.bold))
    ])));

class ProfilePage extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  const ProfilePage({super.key, required this.api, required this.user});
  @override
  Widget build(BuildContext c) => DataPane<RowData>(
      load: () async => resourceOf(await api.get('me')),
      content: (c, u, reload) =>
          ListView(padding: const EdgeInsets.all(20), children: [
            panel(Column(children: [
              const CircleAvatar(
                  radius: 34, child: Icon(Icons.person, size: 36)),
              title(c, textOf(u['name'])),
              info('Email', u['email']),
              info('Телефон', u['phone']),
              info(
                  'Роли',
                  u['roles'] is List
                      ? (u['roles'] as List).map(tr).join(', ')
                      : '—'),
              info('Последний вход', u['last_login_at']),
              OutlinedButton.icon(
                  onPressed: reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Обновить профиль'))
            ])),
            const SizedBox(height: 12),
            panel(const Text(
                'Изменение собственного профиля не предусмотрено API. Управление учётными записями доступно сотрудникам с соответствующими правами.'))
          ]));
}

class CatalogPage extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  final String kind;
  const CatalogPage(
      {super.key, required this.api, required this.user, required this.kind});
  bool get manage =>
      allowed(user, kind == 'services' ? 'services.manage' : 'rooms.manage');
  String get label => {
        'rooms': 'номер',
        'floors': 'этаж',
        'room-types': 'тип номера',
        'services': 'услугу'
      }[kind]!;
  Future<void> edit(BuildContext c, VoidCallback reload, [RowData? row]) async {
    List<FieldSpec> fields;
    switch (kind) {
      case 'rooms':
        final floors = await api.all('floors'),
            types = await api.all('room-types');
        fields = [
          const FieldSpec('number', 'Номер'),
          FieldSpec('floor_id', 'Этаж',
              type: 'int',
              choices: choicesOf(floors, (r) => textOf(r['name']))),
          FieldSpec('room_type_id', 'Тип',
              type: 'int', choices: choicesOf(types, (r) => textOf(r['name']))),
          FieldSpec('status', 'Статус',
              type: 'choice',
              choices: enumOf([
                'available',
                'out_of_service',
                'occupied',
                'cleaning',
                'maintenance'
              ])),
          const FieldSpec('notes', 'Заметки',
              required: false, type: 'multiline')
        ];
        break;
      case 'floors':
        fields = const [
          FieldSpec('number', 'Номер этажа', type: 'int'),
          FieldSpec('name', 'Название')
        ];
        break;
      case 'room-types':
        fields = const [
          FieldSpec('name', 'Название'),
          FieldSpec('capacity', 'Вместимость', type: 'int'),
          FieldSpec('nightly_price', 'Стоимость ночи, ₸', type: 'money'),
          FieldSpec('features', 'Оснащение', required: false, type: 'multiline')
        ];
        break;
      default:
        fields = const [
          FieldSpec('name', 'Название'),
          FieldSpec('price', 'Цена, ₸', type: 'money'),
          FieldSpec('is_active', 'Активна', type: 'bool')
        ];
    }
    if (!c.mounted) return;
    final result = await editForm(
        c,
        row == null ? 'Добавить $label' : 'Редактировать $label',
        fields,
        row ?? {'status': 'available', 'is_active': true},
        (d) =>
            row == null ? api.post(kind, d) : api.put('$kind/${row['id']}', d));
    if (result == true) reload();
  }

  @override
  Widget build(BuildContext c) => RecordList(
      title: 'Добавить $label',
      load: () => api.all(kind),
      add: manage ? (c, r) => edit(c, r) : null,
      item: (c, row, reload) {
        final type = objectOf(row['room_type']);
        final name =
            kind == 'rooms' ? 'Номер ${row['number']}' : textOf(row['name']);
        final subtitle = kind == 'rooms'
            ? '${textOf(objectOf(row['floor'])['name'])} · ${textOf(type['name'])} · ${money(type['nightly_price'])}'
            : kind == 'room-types'
                ? 'Вместимость ${row['capacity']} · ${money(row['nightly_price'])}'
                : kind == 'services'
                    ? '${money(row['price'])} · ${row['is_active'] == true ? 'Активна' : 'Неактивна'}'
                    : 'Этаж ${row['number']}';
        return panel(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(subtitle),
              trailing: kind == 'rooms' ? statusChip(row['status']) : null),
          if (manage)
            Wrap(spacing: 8, children: [
              OutlinedButton(
                  onPressed: () => guarded(c, () => edit(c, reload, row)),
                  child: const Text('Изменить')),
              TextButton(
                  onPressed: () => guarded(c, () async {
                        if (await confirm(c, 'Удалить $name?')) {
                          await api.delete('$kind/${row['id']}');
                          reload();
                        }
                      }),
                  child: const Text('Удалить'))
            ])
        ]));
      });
}

class GuestsPage extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  const GuestsPage({super.key, required this.api, required this.user});
  Future<void> edit(BuildContext c, VoidCallback reload, [RowData? row]) async {
    final fields = [
      const FieldSpec('first_name', 'Имя'),
      const FieldSpec('last_name', 'Фамилия'),
      const FieldSpec('email', 'Email', type: 'email', required: false),
      const FieldSpec('phone', 'Телефон', required: false),
      const FieldSpec('preferences', 'Предпочтения',
          required: false, type: 'multiline'),
      if (allowed(user, 'guests.documents')) ...const [
        FieldSpec('document_type', 'Тип документа', required: false),
        FieldSpec('document_number', 'Номер документа', required: false)
      ],
      if (allowed(user, 'guests.notes'))
        const FieldSpec('notes', 'Заметки', required: false, type: 'multiline')
    ];
    if (await editForm(
            c,
            row == null ? 'Добавить гостя' : 'Изменить гостя',
            fields,
            row ?? {},
            (d) => row == null
                ? api.post('guests', d)
                : api.put('guests/${row['id']}', d)) ==
        true) reload();
  }

  @override
  Widget build(BuildContext c) => RecordList(
      title: 'Добавить гостя',
      load: () => api.all('guests'),
      add: allowed(user, 'guests.manage') ? (c, r) => edit(c, r) : null,
      item: (c, row, reload) =>
          panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(guestName(row),
                style: Theme.of(c)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            info('Email', row['email']),
            info('Телефон', row['phone']),
            Wrap(spacing: 8, children: [
              OutlinedButton(
                  onPressed: () => Navigator.push(
                      c,
                      MaterialPageRoute(
                          builder: (_) => Scaffold(
                              appBar: AppBar(
                                  title: Text('История · ${guestName(row)}')),
                              body: RecordList(
                                  title: '',
                                  load: () =>
                                      api.all('guests/${row['id']}/history'),
                                  item: (c, b, r) => panel(ListTile(
                                      title: Text('Бронь №${b['id']}'),
                                      subtitle: Text(
                                          '${b['check_in']} → ${b['check_out']}'),
                                      trailing: statusChip(b['status']))))))),
                  child: const Text('История')),
              if (allowed(user, 'guests.manage')) ...[
                OutlinedButton(
                    onPressed: () => guarded(c, () => edit(c, reload, row)),
                    child: const Text('Изменить')),
                TextButton(
                    onPressed: () => guarded(c, () async {
                          if (await confirm(c, 'Удалить гостя?')) {
                            await api.delete('guests/${row['id']}');
                            reload();
                          }
                        }),
                    child: const Text('Удалить'))
              ]
            ])
          ])));
}

class BookingsPage extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  const BookingsPage({super.key, required this.api, required this.user});
  Future<void> add(BuildContext c, VoidCallback reload) async {
    final rooms = await api.all('rooms');
    final manage = allowed(user, 'bookings.manage');
    final guests = manage ? await api.all('guests') : <RowData>[];
    if (!c.mounted) return;
    final fields = [
      if (manage)
        FieldSpec('guest_id', 'Гость',
            type: 'int', choices: choicesOf(guests, guestName)),
      FieldSpec('room_id', 'Номер',
          type: 'int',
          choices: choicesOf(
              rooms
                  .where((r) =>
                      !['maintenance', 'out_of_service'].contains(r['status']))
                  .toList(),
              (r) =>
                  '${r['number']} · ${textOf(objectOf(r['room_type'])['name'])}')),
      const FieldSpec('check_in', 'Заезд', type: 'date'),
      const FieldSpec('check_out', 'Выезд', type: 'date'),
      const FieldSpec('guests_count', 'Количество гостей', type: 'int')
    ];
    if (await editForm(
            c,
            'Новая бронь',
            fields,
            {'check_in': day(), 'check_out': day(1), 'guests_count': 1},
            (d) => api.post('bookings', d)) ==
        true) reload();
  }

  @override
  Widget build(BuildContext c) => RecordList(
      title: 'Создать бронь',
      load: () => api.all('bookings'),
      add: allowed(user, 'bookings.create') ? add : null,
      item: (c, b, reload) => panel(ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
              'Бронь №${b['id']} · номер ${textOf(objectOf(b['room'])['number'])}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
              '${guestName(b['guest'])}\n${b['check_in']} → ${b['check_out']} · ${money(b['total_amount'])}'),
          isThreeLine: true,
          trailing: statusChip(b['status']),
          onTap: () async {
            await Navigator.push(
                c,
                MaterialPageRoute(
                    builder: (_) => BookingDetail(
                        api: api, user: user, id: b['id'].toString())));
            reload();
          })));
}

class BookingDetail extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  final String id;
  const BookingDetail(
      {super.key, required this.api, required this.user, required this.id});
  @override
  Widget build(BuildContext c) => Scaffold(
      appBar: AppBar(title: Text('Бронь №$id')),
      body: DataPane<RowData>(
          load: () async => {
                'detail': resourceOf(await api.get('bookings/$id')),
                'invoice': await api.get('bookings/$id/invoice')
              },
          content: (c, d, reload) {
            final b = objectOf(d['detail']),
                invoice = objectOf(d['invoice']),
                amounts = objectOf(invoice['amounts']),
                invoiceBooking = objectOf(invoice['booking']);
            final status = b['status'];
            final open =
                !['cancelled', 'no_show', 'checked_out'].contains(status);
            bool can(String p) => allowed(user, p);
            Future<void> action(
                    String label, Future<dynamic> Function() request) =>
                guarded(c, () async {
                  if (await confirm(c, label)) {
                    await request();
                    reload();
                  }
                });
            final path = 'bookings/$id';
            return ListView(padding: const EdgeInsets.all(20), children: [
              panel(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    statusChip(status),
                    info('Гость', guestName(b['guest'])),
                    info('Номер', objectOf(b['room'])['number']),
                    info('Заезд', b['check_in']),
                    info('Выезд', b['check_out']),
                    info('Гостей', b['guests_count']),
                    info('Цена ночи', money(b['nightly_price'])),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (can('bookings.status') &&
                          can('bookings.manage') &&
                          status == 'pending')
                        FilledButton(
                            onPressed: () => action(
                                'Подтвердить бронь?',
                                () => api.patch(
                                    '$path/status', {'status': 'confirmed'})),
                            child: const Text('Подтвердить')),
                      if (can('bookings.status') &&
                          ['pending', 'confirmed'].contains(status))
                        OutlinedButton(
                            onPressed: () => action(
                                'Отменить бронь?',
                                () => api.patch(
                                    '$path/status', {'status': 'cancelled'})),
                            child: const Text('Отменить')),
                      if (can('bookings.status') &&
                          can('bookings.manage') &&
                          status == 'confirmed')
                        OutlinedButton(
                            onPressed: () => action(
                                'Отметить неявку?',
                                () => api.patch(
                                    '$path/status', {'status': 'no_show'})),
                            child: const Text('Неявка')),
                      if (can('stays.manage') && status == 'confirmed')
                        FilledButton(
                            onPressed: () => action('Заселить гостя?',
                                () => api.post('$path/check-in')),
                            child: const Text('Заселить')),
                      if (can('stays.manage') && status == 'checked_in')
                        FilledButton(
                            onPressed: () => action('Выселить гостя?',
                                () => api.post('$path/check-out')),
                            child: const Text('Выселить')),
                      if (can('stays.override_debt') && status == 'checked_in')
                        OutlinedButton(
                            onPressed: () async {
                              if (await editForm(
                                      c,
                                      'Выселение с задолженностью',
                                      const [
                                        FieldSpec('reason', 'Причина',
                                            type: 'multiline')
                                      ],
                                      {},
                                      (v) => api.post('$path/check-out', v)) ==
                                  true) reload();
                            },
                            child: const Text('Выселить с долгом'))
                    ])
                  ])),
              title(c, 'Счёт'),
              panel(Column(children: [
                info('Всего', money(amounts['total'])),
                info('Оплачено', money(amounts['paid'])),
                info('Остаток', money(amounts['balance'])),
                if (open && can('payments.create'))
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Принять оплату'),
                        onPressed: () async {
                          final random = Random.secure();
                          final key =
                              'flutter-${List.generate(24, (_) => random.nextInt(16).toRadixString(16)).join()}';
                          if (await editForm(
                                  c,
                                  'Оплата (учёт платежа)',
                                  [
                                    const FieldSpec('amount', 'Сумма, ₸',
                                        type: 'money'),
                                    FieldSpec('method', 'Метод',
                                        type: 'choice',
                                        choices: enumOf(
                                            ['cash', 'card', 'transfer'])),
                                    FieldSpec('status', 'Статус',
                                        type: 'choice',
                                        choices: enumOf(['paid', 'pending']))
                                  ],
                                  {
                                    'amount': amounts['balance'],
                                    'method': 'cash',
                                    'status': 'paid'
                                  },
                                  (v) => api.post('$path/payments', v,
                                      {'Idempotency-Key': key})) ==
                              true) reload();
                        }),
                    OutlinedButton(
                        onPressed: () => guarded(c, () async {
                              final services = (await api.all('services'))
                                  .where((r) => r['is_active'] == true)
                                  .toList();
                              if (!c.mounted) return;
                              if (await editForm(
                                      c,
                                      'Начислить услугу',
                                      [
                                        FieldSpec('service_id', 'Услуга',
                                            type: 'int',
                                            choices: choicesOf(
                                                services,
                                                (r) =>
                                                    '${r['name']} · ${money(r['price'])}')),
                                        const FieldSpec(
                                            'quantity', 'Количество',
                                            type: 'int')
                                      ],
                                      {'quantity': 1},
                                      (v) => api.post('$path/services', v)) ==
                                  true) reload();
                            }),
                        child: const Text('Добавить услугу'))
                  ])
              ])),
              title(c, 'Платежи'),
              for (final p in rowsOf(invoiceBooking['payments']))
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: panel(Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${money(p['amount'])} · ${tr(p['method'])}'),
                          info('Статус', tr(p['status'])),
                          info('Возвращено', money(p['refunded_amount'])),
                          if (can('payments.refund') &&
                              ['paid', 'partially_refunded']
                                  .contains(p['status']))
                            TextButton(
                                onPressed: () async {
                                  if (await editForm(
                                          c,
                                          'Возврат платежа',
                                          const [
                                            FieldSpec('amount', 'Сумма, ₸',
                                                type: 'money')
                                          ],
                                          {},
                                          (v) => api.post(
                                              '$path/payments/${p['id']}/refund',
                                              v)) ==
                                      true) reload();
                                },
                                child: const Text('Возврат'))
                        ]))),
              title(c, 'Услуги'),
              for (final s in rowsOf(invoiceBooking['services']))
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: panel(ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(textOf(objectOf(s['service'])['name'])),
                        subtitle: Text('Количество: ${s['quantity']}'),
                        trailing: Text(money(s['total_amount']))))),
              title(c, 'История бронирования'),
              for (final h in rowsOf(b['history']))
                panel(info(textOf(h['event']), h['created_at']))
            ]);
          }));
}

class TasksPage extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  const TasksPage({super.key, required this.api, required this.user});
  bool get manage => allowed(user, 'tasks.manage');
  Future<void> add(BuildContext c, VoidCallback reload) async {
    final rooms = await api.all('rooms'), people = await api.all('assignees');
    if (!c.mounted) return;
    final fields = [
      FieldSpec('room_id', 'Номер',
          type: 'int', choices: choicesOf(rooms, (r) => textOf(r['number']))),
      FieldSpec('assignee_id', 'Исполнитель',
          type: 'int',
          required: false,
          choices: choicesOf(people, (r) => textOf(r['name']))),
      FieldSpec('type', 'Тип',
          type: 'choice',
          choices: enumOf([
            'checkout_cleaning',
            'scheduled_cleaning',
            'inspection',
            'maintenance',
            'repair'
          ])),
      FieldSpec('priority', 'Приоритет',
          type: 'choice', choices: enumOf(['low', 'normal', 'high', 'urgent'])),
      const FieldSpec('notes', 'Заметки', type: 'multiline', required: false)
    ];
    if (await editForm(
            c,
            'Новая задача',
            fields,
            {'type': 'scheduled_cleaning', 'priority': 'normal'},
            (d) => api.post('tasks', d)) ==
        true) reload();
  }

  @override
  Widget build(BuildContext c) => RecordList(
      title: 'Создать задачу',
      load: () => api.all('tasks'),
      add: manage ? add : null,
      item: (c, t, reload) {
        final path = 'tasks/${t['id']}';
        final s = t['status'];
        Future<void> transition(String to) => guarded(c, () async {
              if (await confirm(c, 'Изменить статус задачи: ${tr(to)}?')) {
                await api.patch('$path/status', {'status': to});
                reload();
              }
            });
        return panel(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                  '${tr(t['type'])} · номер ${textOf(objectOf(t['room'])['number'])}'),
              subtitle: Text(
                  'Приоритет: ${tr(t['priority'])} · ${textOf(objectOf(t['assignee'])['name'])}'),
              trailing: statusChip(s)),
          if (t['notes'] != null) Text('${t['notes']}'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (manage && ['pending', 'assigned'].contains(s))
              OutlinedButton(
                  onPressed: () => guarded(c, () async {
                        final people = await api.all('assignees');
                        if (!c.mounted) return;
                        if (await editForm(
                                c,
                                'Назначение задачи',
                                [
                                  FieldSpec('assignee_id', 'Исполнитель',
                                      type: 'int',
                                      choices: choicesOf(
                                          people, (r) => textOf(r['name'])))
                                ],
                                t,
                                (v) => api.patch('$path/assign', v)) ==
                            true) reload();
                      }),
                  child: const Text('Назначить')),
            if (allowed(user, 'tasks.update') && s == 'assigned')
              FilledButton(
                  onPressed: () => transition('in_progress'),
                  child: const Text('Начать')),
            if (allowed(user, 'tasks.update') && s == 'in_progress')
              FilledButton(
                  onPressed: () => transition('completed'),
                  child: const Text('Завершить')),
            if (manage &&
                allowed(user, 'tasks.update') &&
                ['pending', 'assigned', 'in_progress'].contains(s))
              TextButton(
                  onPressed: () => transition('cancelled'),
                  child: const Text('Отменить'))
          ])
        ]));
      });
}

class CalendarPage extends StatefulWidget {
  final HotelApi api;
  const CalendarPage({super.key, required this.api});
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  String from = day(), to = day(14);
  int version = 0;
  @override
  Widget build(BuildContext c) => Column(children: [
        Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('$from → $to (выезд не включается)'),
                  OutlinedButton.icon(
                      icon: const Icon(Icons.date_range),
                      label: const Text('Период'),
                      onPressed: () async {
                        await editForm(c, 'Период календаря', const [
                          FieldSpec('from', 'С', type: 'date'),
                          FieldSpec('to', 'До', type: 'date')
                        ], {
                          'from': from,
                          'to': to
                        }, (d) async {
                          final a = DateTime.parse(d['from']),
                              b = DateTime.parse(d['to']);
                          if (!b.isAfter(a) || b.difference(a).inDays > 62)
                            throw const FormatException(
                                'Выберите период от 1 до 62 дней');
                          if (mounted)
                            setState(() {
                              from = d['from'];
                              to = d['to'];
                              version++;
                            });
                        });
                      })
                ])),
        Expanded(
            child: DataPane<List<RowData>>(
                key: ValueKey(version),
                load: () async => rowsOf(
                    await widget.api.get('calendar', {'from': from, 'to': to})),
                content: (c, rooms, reload) {
                  final start = DateTime.parse(from), end = DateTime.parse(to);
                  final days = List.generate(
                      end.difference(start).inDays,
                      (i) => start
                          .add(Duration(days: i))
                          .toIso8601String()
                          .substring(0, 10));
                  return Column(children: [
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(children: [
                          const Text('Бирюзовый: есть бронь на ночь'),
                          const Spacer(),
                          IconButton(
                              onPressed: reload,
                              icon: const Icon(Icons.refresh))
                        ])),
                    Expanded(
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                                width: 116 + days.length * 51.0,
                                child: Column(children: [
                                  Row(children: [
                                    const SizedBox(
                                        width: 116, child: Text('Номер')),
                                    for (final d in days)
                                      SizedBox(
                                          width: 51,
                                          child: Text(d.substring(5),
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(
                                                  fontSize: 11)))
                                  ]),
                                  const SizedBox(height: 8),
                                  Expanded(
                                      child: ListView.builder(
                                          itemCount: rooms.length,
                                          itemBuilder: (c, i) {
                                            final r = rooms[i],
                                                bookings =
                                                    rowsOf(r['bookings']);
                                            return Row(children: [
                                              SizedBox(
                                                  width: 116,
                                                  height: 37,
                                                  child: Center(
                                                      child: Text(
                                                          '${r['number']} · ${textOf(objectOf(r['room_type'])['name'])}',
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize:
                                                                      12)))),
                                              for (final d in days)
                                                Builder(builder: (c) {
                                                  final hits = bookings
                                                      .where((b) =>
                                                          '${b['check_in']}'
                                                                  .compareTo(
                                                                      d) <=
                                                              0 &&
                                                          '${b['check_out']}'
                                                                  .compareTo(
                                                                      d) >
                                                              0)
                                                      .toList();
                                                  final has = hits.isNotEmpty;
                                                  return Container(
                                                      width: 49,
                                                      height: 29,
                                                      margin:
                                                          const EdgeInsets.only(
                                                              right: 2),
                                                      decoration: BoxDecoration(
                                                          color: has
                                                              ? const Color(
                                                                  0xFF167D79)
                                                              : Colors.white,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                  4),
                                                          border: Border.all(
                                                              color: const Color(
                                                                  0xFFE0E6EA))),
                                                      child: has
                                                          ? Tooltip(
                                                              message: hits
                                                                  .map((b) =>
                                                                      '${b['check_in']} → ${b['check_out']} ${b['status'] != null ? tr(b['status']) : ''}')
                                                                  .join('\n'),
                                                              child: const Icon(
                                                                  Icons.event_available,
                                                                  color: Colors.white,
                                                                  size: 15))
                                                          : null);
                                                })
                                            ]);
                                          }))
                                ]))))
                  ]);
                }))
      ]);
}

class ReportsPage extends StatefulWidget {
  final HotelApi api;
  final RowData user;
  const ReportsPage({super.key, required this.api, required this.user});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  RowData filter = {'from': day(), 'to': day(30)};
  int version = 0;
  @override
  Widget build(BuildContext c) => DataPane<RowData>(
      key: ValueKey(version),
      load: () async => objectOf(await widget.api.get('reports', filter)),
      content: (c, d, reload) {
        final kpis = {
          'occupancy_percent': 'Загрузка, %',
          'room_nights': 'Номеро-ночи',
          'available_nights': 'Доступные номеро-ночи',
          'average_stay': 'Средняя длительность',
          'cancellations': 'Отмены',
          'room_revenue': 'Выручка за номера',
          'debt': 'Задолженность',
          'adr': 'ADR',
          'revpar': 'RevPAR'
        };
        return ListView(padding: const EdgeInsets.all(20), children: [
          panel(Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${filter['from']} → ${filter['to']}'),
                OutlinedButton.icon(
                    onPressed: () => guarded(c, () async {
                          final floors = allowed(widget.user, 'rooms.view')
                              ? await widget.api.all('floors')
                              : <RowData>[];
                          if (!c.mounted) return;
                          await editForm(
                              c,
                              'Фильтр отчёта',
                              [
                                const FieldSpec('from', 'С', type: 'date'),
                                const FieldSpec('to', 'До (не включая)',
                                    type: 'date'),
                                if (floors.isNotEmpty)
                                  FieldSpec('floor_id', 'Этаж',
                                      type: 'int',
                                      required: false,
                                      choices: choicesOf(
                                          floors, (r) => textOf(r['name'])))
                              ],
                              filter, (v) async {
                            final next = Map<String, dynamic>.from(v)
                              ..removeWhere((k, v) => v == null);
                            final a = DateTime.parse(next['from']),
                                b = DateTime.parse(next['to']);
                            if (!b.isAfter(a) || b.difference(a).inDays > 366)
                              throw const FormatException(
                                  'Период от 1 до 366 дней');
                            if (mounted)
                              setState(() {
                                filter = next;
                                version++;
                              });
                          });
                        }),
                    icon: const Icon(Icons.tune),
                    label: const Text('Фильтр')),
                IconButton(onPressed: reload, icon: const Icon(Icons.refresh))
              ])),
          const SizedBox(height: 14),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final e in kpis.entries)
              if (d.containsKey(e.key))
                metric(
                    c,
                    e.value,
                    ['room_revenue', 'debt', 'adr', 'revpar'].contains(e.key)
                        ? money(d[e.key])
                        : d[e.key])
          ]),
          title(c, 'Занятые номера по дням'),
          panel(Column(children: [
            for (final e in objectOf(d['daily']).entries)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    SizedBox(
                        width: 94,
                        child:
                            Text(e.key, style: const TextStyle(fontSize: 12))),
                    Expanded(
                        child: LinearProgressIndicator(
                            value: ((num.tryParse('${e.value}') ?? 0) /
                                    max(
                                        1,
                                        objectOf(d['daily']).values.fold<num>(
                                            1,
                                            (a, v) => max(
                                                a, num.tryParse('$v') ?? 0))))
                                .clamp(0, 1)
                                .toDouble(),
                            minHeight: 8)),
                    const SizedBox(width: 10),
                    Text('${e.value}')
                  ]))
          ])),
          title(c, 'Уборка'),
          panel(Column(children: [
            for (final e in objectOf(d['housekeeping']).entries)
              info(tr(e.key), e.value),
            if (objectOf(d['housekeeping']).isEmpty) const Text('Нет задач')
          ])),
          for (final pair
              in {'arrivals': 'Заезды', 'departures': 'Выезды'}.entries) ...[
            title(c, pair.value),
            if (rowsOf(d[pair.key]).isEmpty) panel(const Text('Нет записей')),
            for (final r in rowsOf(d[pair.key]))
              Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: panel(ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${r['date']} · номер ${r['room']}'),
                      subtitle: Text(textOf(r['guest'])),
                      trailing: statusChip(r['status']))))
          ],
          if (allowed(widget.user, 'reports.export')) ...[
            title(c, 'Экспорт отчётов'),
            panel(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                  'Создание задания экспорта на сервере. Готовые файлы можно скачать в существующем веб-интерфейсе.'),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                FilledButton(
                    onPressed: () => guarded(c, () async {
                          if (await editForm(
                                      c,
                                      'Экспорт',
                                      [
                                        FieldSpec('format', 'Формат',
                                            type: 'choice',
                                            choices: const {
                                              'csv': 'CSV',
                                              'xlsx': 'XLSX'
                                            })
                                      ],
                                      {'format': 'csv'},
                                      (v) => widget.api.post('reports/export',
                                          {...filter, ...v})) ==
                                  true &&
                              c.mounted)
                            ScaffoldMessenger.of(c).showSnackBar(const SnackBar(
                                content: Text('Задание экспорта создано')));
                        }),
                    child: const Text('Создать экспорт')),
                OutlinedButton(
                    onPressed: () => Navigator.push(
                        c,
                        MaterialPageRoute(
                            builder: (_) => Scaffold(
                                appBar: AppBar(title: const Text('Экспорты')),
                                body: RecordList(
                                    title: '',
                                    load: () =>
                                        widget.api.all('reports/exports'),
                                    item: (c, r, reload) => panel(ListTile(
                                        title: Text(
                                            'Экспорт №${r['id']} · ${r['format']}'),
                                        subtitle: Text(textOf(r['created_at'])),
                                        trailing: statusChip(r['status']))))))),
                    child: const Text('История экспорта'))
              ])
            ]))
          ]
        ]);
      });
}

class UsersPage extends StatelessWidget {
  final HotelApi api;
  final RowData user;
  const UsersPage({super.key, required this.api, required this.user});
  Future<void> edit(BuildContext c, VoidCallback reload, [RowData? row]) async {
    final roles = await api.all('roles');
    if (!c.mounted) return;
    final isSuper = (user['roles'] is List &&
        (user['roles'] as List).contains('super_admin'));
    final choices = {
      for (final r in roles)
        if (isSuper || r['slug'] != 'super_admin') '${r['slug']}': tr(r['slug'])
    };
    final fields = [
      const FieldSpec('name', 'Имя'),
      const FieldSpec('email', 'Email', type: 'email'),
      const FieldSpec('phone', 'Телефон', required: false),
      const FieldSpec('avatar', 'URL аватара', required: false),
      FieldSpec('password', 'Пароль (от 12 символов)',
          type: 'password', required: row == null),
      const FieldSpec('is_active', 'Активен', type: 'bool'),
      FieldSpec('roles', 'Роли', type: 'multi', choices: choices)
    ];
    if (await editForm(
            c,
            row == null ? 'Добавить пользователя' : 'Изменить пользователя',
            fields,
            row ?? {'is_active': true, 'roles': <String>[]},
            (d) => row == null
                ? api.post('users', d)
                : api.put('users/${row['id']}', d)) ==
        true) reload();
  }

  @override
  Widget build(BuildContext c) => RecordList(
      title: 'Добавить пользователя',
      load: () => api.all('users'),
      add: (c, r) => edit(c, r),
      item: (c, row, reload) {
        final roles = row['roles'] is List ? row['roles'] as List : [];
        final canEdit = !roles.contains('super_admin') ||
            (user['roles'] is List &&
                (user['roles'] as List).contains('super_admin'));
        return panel(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(textOf(row['name'])),
              subtitle: Text(textOf(row['email'])),
              trailing: Chip(
                  label:
                      Text(row['is_active'] == true ? 'Активен' : 'Отключён'))),
          Text(roles.map(tr).join(', ')),
          if (canEdit)
            OutlinedButton(
                onPressed: () => guarded(c, () => edit(c, reload, row)),
                child: const Text('Изменить'))
        ]));
      });
}
