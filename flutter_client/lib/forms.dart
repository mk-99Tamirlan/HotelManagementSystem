import 'package:flutter/material.dart';
import 'api.dart';
import 'models.dart';

class FieldSpec {
  final String key, label, type;
  final bool required;
  final Map<String, String> choices;
  const FieldSpec(this.key, this.label,
      {this.type = 'text', this.required = true, this.choices = const {}});
}

Map<String, String> choicesOf(
        List<RowData> rows, String Function(RowData) label) =>
    {for (final r in rows) '${r['id']}': label(r)};
Map<String, String> enumOf(List<String> values) =>
    {for (final v in values) v: tr(v)};
Future<bool?> editForm(
        BuildContext context,
        String title,
        List<FieldSpec> fields,
        RowData initial,
        Future<dynamic> Function(RowData) save) =>
    showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _EditForm(
            title: title, fields: fields, initial: initial, save: save));

class _EditForm extends StatefulWidget {
  final String title;
  final List<FieldSpec> fields;
  final RowData initial;
  final Future<dynamic> Function(RowData) save;
  const _EditForm(
      {required this.title,
      required this.fields,
      required this.initial,
      required this.save});
  @override
  State<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends State<_EditForm> {
  final _key = GlobalKey<FormState>();
  final values = <String, dynamic>{};
  final controllers = <String, TextEditingController>{};
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      final v = widget.initial[f.key];
      values[f.key] = f.type == 'bool'
          ? v == true
          : f.type == 'multi'
              ? (v is List ? v.map((e) => '$e').toSet() : <String>{})
              : v?.toString() ?? '';
      if (f.choices.isEmpty && f.type != 'bool' && f.type != 'multi')
        controllers[f.key] =
            TextEditingController(text: values[f.key] as String);
    }
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? validate(FieldSpec f, String? v) {
    final s = (v ?? '').trim();
    if (f.required && s.isEmpty) return 'Заполните поле';
    if (s.isEmpty) return null;
    if (f.type == 'int' && int.tryParse(s) == null)
      return 'Введите целое число';
    if (f.type == 'money' &&
        !RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(s.replaceAll(',', '.')))
      return 'Введите сумму, например 1500.00';
    if (f.type == 'date') {
      final d = DateTime.tryParse(s);
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) ||
          d == null ||
          d.toIso8601String().substring(0, 10) != s) return 'Формат ГГГГ-ММ-ДД';
    }
    return null;
  }

  Future<void> submit() async {
    if (!_key.currentState!.validate()) return;
    final result = <String, dynamic>{};
    for (final f in widget.fields) {
      final v = values[f.key];
      if (f.type == 'bool') {
        result[f.key] = v;
        continue;
      }
      if (f.type == 'multi') {
        final s = v as Set<String>;
        if (f.required && s.isEmpty) {
          setState(() => error = 'Выберите хотя бы одну роль');
          return;
        }
        result[f.key] = s.toList();
        continue;
      }
      final s = (controllers[f.key]?.text ?? v.toString()).trim();
      if (s.isEmpty) {
        if (f.type != 'password') result[f.key] = null;
        continue;
      }
      result[f.key] = f.type == 'int'
          ? int.parse(s)
          : f.type == 'money'
              ? s.replaceAll(',', '.')
              : f.type == 'password'
                  ? controllers[f.key]!.text
                  : s;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.save(result);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(FieldSpec f) {
    if (f.type == 'bool')
      return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label),
          value: values[f.key] == true,
          onChanged: busy ? null : (v) => setState(() => values[f.key] = v));
    if (f.type == 'multi') {
      final selected = values[f.key] as Set<String>;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(f.label),
        Wrap(
            spacing: 8,
            children: f.choices.entries
                .map((e) => FilterChip(
                    label: Text(e.value),
                    selected: selected.contains(e.key),
                    onSelected: busy
                        ? null
                        : (v) => setState(() {
                              if (v) {
                                selected.add(e.key);
                              } else {
                                selected.remove(e.key);
                              }
                            })))
                .toList())
      ]);
    }
    if (f.choices.isNotEmpty || f.type == 'choice') {
      final value = values[f.key] as String;
      return DropdownButtonFormField<String>(
          value: f.choices.containsKey(value) ? value : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: f.label),
          items: [
            if (!f.required)
              const DropdownMenuItem(value: '', child: Text('Не выбрано')),
            ...f.choices.entries.map((e) => DropdownMenuItem(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis)))
          ],
          onChanged:
              busy ? null : (v) => setState(() => values[f.key] = v ?? ''),
          validator: (v) => validate(f, v));
    }
    final c = controllers[f.key]!;
    return TextFormField(
        controller: c,
        enabled: !busy,
        obscureText: f.type == 'password',
        maxLines: f.type == 'multiline' ? 3 : 1,
        keyboardType: f.type == 'int'
            ? TextInputType.number
            : f.type == 'money'
                ? const TextInputType.numberWithOptions(decimal: true)
                : f.type == 'email'
                    ? TextInputType.emailAddress
                    : TextInputType.text,
        decoration: InputDecoration(
            labelText: f.label,
            hintText: f.type == 'date' ? 'ГГГГ-ММ-ДД' : null,
            suffixIcon: f.type == 'date'
                ? IconButton(
                    icon: const Icon(Icons.calendar_month_outlined),
                    onPressed: busy
                        ? null
                        : () async {
                            final n = DateTime.now();
                            final pick = await showDatePicker(
                                context: context,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2100),
                                initialDate: DateTime.tryParse(c.text) ?? n);
                            if (pick != null && mounted)
                              c.text = pick.toIso8601String().substring(0, 10);
                          })
                : null),
        validator: (v) => validate(f, v));
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !busy,
      child: AlertDialog(
          title: Text(widget.title),
          content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                  child: Form(
                      key: _key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final f in widget.fields)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: field(f)),
                        if (error != null)
                          Text(error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))
                      ])))),
          actions: [
            TextButton(
                onPressed: busy ? null : () => Navigator.pop(context, false),
                child: const Text('Отмена')),
            FilledButton(
                onPressed: busy ? null : submit,
                child: Text(busy ? 'Выполняется…' : 'Сохранить'))
          ]));
}
