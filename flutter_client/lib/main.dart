import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';
import 'forms.dart';
import 'pages.dart';

void main() => runApp(const HotelApp());
const navy = Color(0xFF142B40),
    teal = Color(0xFF167D79),
    canvas = Color(0xFFF2F5F6);

class HotelApp extends StatelessWidget {
  const HotelApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Hotel Management System',
      theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
              seedColor: teal, primary: teal, surface: Colors.white),
          scaffoldBackgroundColor: canvas,
          inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14))),
      home: const SessionPage());
}

class SessionPage extends StatefulWidget {
  const SessionPage({super.key});
  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  final address = TextEditingController(
      text: const String.fromEnvironment('HOTEL_SERVER', defaultValue: '')
              .isNotEmpty
          ? const String.fromEnvironment('HOTEL_SERVER')
          : (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
              ? 'http://10.0.2.2:8080'
              : 'http://localhost:8080');
  final origin = TextEditingController(
      text: kIsWeb
          ? Uri.base.origin
          : const String.fromEnvironment('HOTEL_ORIGIN',
              defaultValue: 'http://localhost:8080'));
  final email = TextEditingController(text: 'admin@hotel.test'),
      password = TextEditingController();
  HotelApi? api;
  RowData? user;
  bool busy = false, showPassword = false, settings = false;
  String? error;
  @override
  void dispose() {
    api?.close();
    address.dispose();
    origin.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => error = 'Введите email и пароль');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    HotelApi? candidate;
    try {
      candidate = HotelApi(address.text, origin.text);
      await candidate.get('health');
      final u = await candidate.login(email.text.trim(), password.text);
      if (u['id'] == null)
        throw const ApiException(0, 'Сервер не вернул профиль пользователя.');
      if (!mounted) {
        candidate.close();
        return;
      }
      api?.close();
      setState(() {
        api = candidate;
        user = u;
        password.clear();
      });
    } catch (e) {
      candidate?.close();
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> register() async {
    await editForm(context, 'Регистрация гостя', const [
      FieldSpec('name', 'Имя и фамилия'),
      FieldSpec('email', 'Email', type: 'email'),
      FieldSpec('phone', 'Телефон', required: false),
      FieldSpec('password', 'Пароль (от 12 символов)', type: 'password'),
      FieldSpec('password_confirmation', 'Повторите пароль', type: 'password')
    ], {}, (d) async {
      if (d['password'] != d['password_confirmation'])
        throw const FormatException('Пароли не совпадают');
      final candidate = HotelApi(address.text, origin.text);
      try {
        final u = await candidate.register(d);
        if (!mounted) {
          candidate.close();
          return;
        }
        api?.close();
        setState(() {
          api = candidate;
          user = u;
          password.clear();
          error = null;
        });
      } catch (_) {
        candidate.close();
        rethrow;
      }
    });
  }

  Future<void> logout() async {
    final client = api;
    try {
      await client?.logout();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Не удалось завершить сессию: $e')));
      return;
    }
    client?.close();
    if (mounted)
      setState(() {
        api = null;
        user = null;
        password.clear();
        error = null;
      });
  }

  @override
  Widget build(BuildContext context) {
    if (api != null && user != null)
      return HotelShell(api: api!, user: user!, onLogout: logout);
    return Scaffold(
        body: Center(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Icon(Icons.apartment_rounded,
                              color: teal, size: 56),
                          const SizedBox(height: 14),
                          Text('HOTEL',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .displaySmall
                                  ?.copyWith(
                                      color: navy,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 5)),
                          const Text('MANAGEMENT SYSTEM',
                              textAlign: TextAlign.center,
                              style: TextStyle(letterSpacing: 2, color: navy)),
                          const SizedBox(height: 24),
                          Card(
                              child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text('Вход в систему',
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineSmall
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.bold)),
                                        const SizedBox(height: 8),
                                        const Text(
                                            'Войдите с существующей учётной записью гостиницы.'),
                                        const SizedBox(height: 20),
                                        TextField(
                                            controller: email,
                                            enabled: !busy,
                                            keyboardType:
                                                TextInputType.emailAddress,
                                            decoration: const InputDecoration(
                                                labelText: 'Email',
                                                prefixIcon:
                                                    Icon(Icons.mail_outline))),
                                        const SizedBox(height: 12),
                                        TextField(
                                            controller: password,
                                            enabled: !busy,
                                            obscureText: !showPassword,
                                            onSubmitted: (_) {
                                              if (!busy) login();
                                            },
                                            decoration: InputDecoration(
                                                labelText: 'Пароль',
                                                prefixIcon: const Icon(
                                                    Icons.lock_outline),
                                                suffixIcon: IconButton(
                                                    onPressed: () => setState(
                                                        () => showPassword =
                                                            !showPassword),
                                                    icon: Icon(showPassword
                                                        ? Icons.visibility_off
                                                        : Icons.visibility)))),
                                        const SizedBox(height: 14),
                                        if (error != null)
                                          Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 10),
                                              child: Text(error!,
                                                  style: TextStyle(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .error))),
                                        FilledButton(
                                            onPressed: busy ? null : login,
                                            child: Padding(
                                                padding:
                                                    const EdgeInsets.all(10),
                                                child: Text(busy
                                                    ? 'Подключение…'
                                                    : 'Войти'))),
                                        TextButton(
                                            onPressed: busy ? null : register,
                                            child: const Text(
                                                'Зарегистрироваться как гость')),
                                        const Divider(),
                                        TextButton.icon(
                                            onPressed: busy
                                                ? null
                                                : () => setState(
                                                    () => settings = !settings),
                                            icon: const Icon(
                                                Icons.settings_outlined),
                                            label: const Text(
                                                'Настройки подключения')),
                                        if (settings) ...[
                                          TextField(
                                              controller: address,
                                              enabled: !busy,
                                              readOnly: kIsWeb,
                                              decoration: const InputDecoration(
                                                  labelText: 'Адрес сервера')),
                                          const SizedBox(height: 10),
                                          TextField(
                                              controller: origin,
                                              enabled: !busy,
                                              readOnly: kIsWeb,
                                              decoration: const InputDecoration(
                                                  labelText:
                                                      'Origin (Sanctum)')),
                                          const SizedBox(height: 8),
                                          Text(kIsWeb
                                              ? 'Flutter Web: localhost:5173. Laravel: localhost:8080. Cookie и CSRF обрабатывает браузер.'
                                              : 'Windows: localhost:8080. Android Emulator: 10.0.2.2:8080. Origin должен быть разрешён в Sanctum.')
                                        ]
                                      ]))),
                          const SizedBox(height: 14),
                          Text('Сервер: ${address.text}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.black54)),
                          const Text('Существующий Laravel API • KZT',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.black54))
                        ])))));
  }
}

class _Nav {
  final String label;
  final IconData icon;
  final Widget Function() builder;
  const _Nav(this.label, this.icon, this.builder);
}

class HotelShell extends StatefulWidget {
  final HotelApi api;
  final RowData user;
  final Future<void> Function() onLogout;
  const HotelShell(
      {super.key,
      required this.api,
      required this.user,
      required this.onLogout});
  @override
  State<HotelShell> createState() => _HotelShellState();
}

class _HotelShellState extends State<HotelShell> {
  int selected = 0;
  bool leaving = false;
  @override
  Widget build(BuildContext context) {
    final a = widget.api, u = widget.user;
    bool can(String p) => allowed(u, p);
    final nav = [
      _Nav('Обзор', Icons.dashboard_outlined,
          () => OverviewPage(api: a, user: u)),
      if (can('rooms.view'))
        _Nav('Номера', Icons.meeting_room_outlined,
            () => CatalogPage(api: a, user: u, kind: 'rooms')),
      if (can('rooms.view'))
        _Nav('Календарь', Icons.calendar_month_outlined,
            () => CalendarPage(api: a)),
      if (can('bookings.view'))
        _Nav('Бронирования', Icons.book_online_outlined,
            () => BookingsPage(api: a, user: u)),
      if (can('guests.view'))
        _Nav('Гости', Icons.people_outline, () => GuestsPage(api: a, user: u)),
      if (can('tasks.view'))
        _Nav('Уборка', Icons.cleaning_services_outlined,
            () => TasksPage(api: a, user: u)),
      if (can('payments.view'))
        _Nav('Услуги', Icons.room_service_outlined,
            () => CatalogPage(api: a, user: u, kind: 'services')),
      if (can('rooms.view') && can('rooms.manage')) ...[
        _Nav('Этажи', Icons.layers_outlined,
            () => CatalogPage(api: a, user: u, kind: 'floors')),
        _Nav('Типы номеров', Icons.king_bed_outlined,
            () => CatalogPage(api: a, user: u, kind: 'room-types'))
      ],
      if (can('reports.view'))
        _Nav('Отчёты', Icons.insights_outlined,
            () => ReportsPage(api: a, user: u)),
      if (can('users.manage'))
        _Nav('Пользователи', Icons.admin_panel_settings_outlined,
            () => UsersPage(api: a, user: u)),
      _Nav('Профиль', Icons.person_outline, () => ProfilePage(api: a, user: u))
    ];
    if (selected >= nav.length) selected = 0;
    final roles =
        (u['roles'] is List ? (u['roles'] as List).map(tr).join(', ') : '');
    Widget menu(bool close) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.apartment, color: Colors.white, size: 32),
                    const SizedBox(height: 8),
                    const Text('HOTEL',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 23,
                            letterSpacing: 3)),
                    Text(textOf(u['name']),
                        style: const TextStyle(color: Colors.white)),
                    Text(roles,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12))
                  ])),
          Expanded(
              child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  children: [
                for (var i = 0; i < nav.length; i++)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: ListTile(
                          selected: i == selected,
                          selectedTileColor: const Color(0xFF23535F),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          leading: Icon(nav[i].icon, color: Colors.white70),
                          title: Text(nav[i].label,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14)),
                          onTap: () {
                            if (close) Navigator.pop(context);
                            setState(() => selected = i);
                          }))
              ])),
          ListTile(
              leading: const Icon(Icons.logout, color: Colors.white70),
              title: const Text('Выйти', style: TextStyle(color: Colors.white)),
              onTap: leaving
                  ? null
                  : () async {
                      if (close) Navigator.pop(context);
                      setState(() => leaving = true);
                      await widget.onLogout();
                      if (mounted) setState(() => leaving = false);
                    })
        ]);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      final content = KeyedSubtree(
          key: ValueKey(nav[selected].label), child: nav[selected].builder());
      return Scaffold(
          appBar: AppBar(
              backgroundColor: Colors.white,
              title: Text(nav[selected].label,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              actions: [
                if (wide)
                  Padding(
                      padding: const EdgeInsets.only(right: 20),
                      child: Center(child: Text(roles))),
                const Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: Icon(Icons.apartment_outlined, color: teal))
              ]),
          drawer: wide
              ? null
              : Drawer(
                  backgroundColor: navy, child: SafeArea(child: menu(true))),
          body: Row(children: [
            if (wide)
              SizedBox(
                  width: 236,
                  child: ColoredBox(color: navy, child: menu(false))),
            Expanded(child: content)
          ]));
    });
  }
}
