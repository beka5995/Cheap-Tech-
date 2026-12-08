import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../database/account_store.dart';
import '../state/auth.dart';
import '../state/planner.dart';
import 'design.dart';

class AccountPanel extends StatelessWidget {
  const AccountPanel({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthCubit?>();
    if (auth == null) {
      return const Panel(child: Text('Account storage is unavailable.'));
    }
    final state = auth.state;
    final user = state.account;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(user?.email ?? 'Sign in'),
          if (state.error case final error?) Text(error),
          if (user == null)
            FilledButton.tonal(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const _LoginPage()),
              ),
              child: const Text('Sign in or register'),
            )
          else
            TextButton(
              onPressed: state.working ? null : auth.signOut,
              child: const Text('Sign out'),
            ),
        ],
      ),
    );
  }
}

class _LoginPage extends StatefulWidget {
  const _LoginPage();
  @override
  State<_LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<_LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _key = GlobalKey<FormState>();
  bool _register = false;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthCubit, AuthState>(
    listenWhen: (before, after) =>
        before.account == null && after.account != null,
    listener: (context, _) => Navigator.pop(context),
    builder: (context, state) => Scaffold(
      appBar: AppBar(title: Text(_register ? 'Create account' : 'Sign in')),
      body: ScrollPage(
        children: [
          Panel(
            child: Form(
              key: _key,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                    validator: (value) =>
                        RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(value?.trim() ?? '')
                        ? null
                        : 'Enter a valid email address.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    maxLength: 128,
                    decoration: const InputDecoration(labelText: 'Password'),
                    validator: (value) => (value?.length ?? 0) >= 8
                        ? null
                        : 'Use at least 8 characters.',
                  ),
                  if (state.error case final error?) Text(error),
                  if (state.working) const LinearProgressIndicator(),
                  FilledButton(
                    onPressed: state.working
                        ? null
                        : () {
                            if (_key.currentState!.validate()) {
                              context.read<AuthCubit>().authenticate(
                                _email.text,
                                _password.text,
                                register: _register,
                              );
                            }
                          },
                    child: Text(_register ? 'Register' : 'Sign in'),
                  ),
                  TextButton(
                    onPressed: state.working
                        ? null
                        : () => setState(() => _register = !_register),
                    child: Text(
                      _register ? 'I have an account' : 'Create an account',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class NotesPage extends StatelessWidget {
  const NotesPage({super.key, this.initialModel});
  final String? initialModel;
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthCubit?>();
    final account = auth?.state.account;
    final store = context.read<PlannerBloc>().store;
    return Scaffold(
      appBar: AppBar(title: const Text('Device notes')),
      body: account == null
          ? _NotesList(
              key: const ValueKey('device-notes'),
              initialModel: initialModel,
              load: () async {
                final data = await store.read('device-notes');
                return [
                  for (final row in data['notes'] as List? ?? [])
                    PersonalNote(
                      row['id'] as int,
                      row['model'] as String,
                      row['text'] as String,
                    ),
                ];
              },
              save: (notes) => store.write('device-notes', {
                'notes': [
                  for (final note in notes)
                    {'id': note.id, 'model': note.model, 'text': note.text},
                ],
              }),
            )
          : _NotesList(
              key: ValueKey(account.id),
              initialModel: initialModel,
              load: () => auth!.accounts.notes(account.id),
              create: (model, text) =>
                  auth!.accounts.createNote(account.id, model, text),
              remove: (id) => auth!.accounts.removeNote(account.id, id),
            ),
    );
  }
}

class _NotesList extends StatefulWidget {
  const _NotesList({
    super.key,
    required this.load,
    this.save,
    this.create,
    this.remove,
    this.initialModel,
  });
  final Future<List<PersonalNote>> Function() load;
  final Future<void> Function(List<PersonalNote>)? save;
  final Future<void> Function(String, String)? create;
  final Future<void> Function(int)? remove;
  final String? initialModel;

  @override
  State<_NotesList> createState() => _NotesListState();
}

class _NotesListState extends State<_NotesList> {
  late Future<List<PersonalNote>> _notes = widget.load();
  bool _saving = false;

  void _reload() => setState(() => _notes = widget.load());

  Future<void> _mutate(Future<void> Function() action, String error) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
      if (mounted) _reload();
    } catch (_) {
      if (mounted) toast(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _add() async {
    var model = widget.initialModel ?? '';
    var note = '';
    final key = GlobalKey<FormState>();
    final values = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New note'),
        content: Form(
          key: key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: model,
                  maxLength: 100,
                  decoration: const InputDecoration(labelText: 'Model'),
                  onChanged: (value) => model = value.trim(),
                  validator: (value) =>
                      (value?.trim().isEmpty ?? true) ? 'Enter a model.' : null,
                ),
                TextFormField(
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Note'),
                  onChanged: (value) => note = value.trim(),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(context, (model, note));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (values == null || !mounted) return;
    await _mutate(() async {
      if (widget.create case final create?) {
        await create(values.$1, values.$2);
      } else {
        final notes = await _notes;
        final nextId = (notes.firstOrNull?.id ?? 0) + 1;
        await widget.save!([
          PersonalNote(nextId, values.$1, values.$2),
          ...notes,
        ]);
      }
    }, 'Could not save the note.');
  }

  Future<void> _remove(int id) => _mutate(() async {
    if (widget.remove case final remove?) {
      await remove(id);
    } else {
      final notes = await _notes;
      await widget.save!([
        for (final note in notes)
          if (note.id != id) note,
      ]);
    }
  }, 'Could not delete the note.');

  @override
  Widget build(BuildContext context) => FutureBuilder<List<PersonalNote>>(
    future: _notes,
    builder: (context, snapshot) {
      final notes = snapshot.data ?? [];
      return ScrollPage(
        children: [
          FilledButton.tonalIcon(
            onPressed:
                !_saving &&
                    snapshot.connectionState == ConnectionState.done &&
                    !snapshot.hasError
                ? _add
                : null,
            icon: const Icon(Icons.note_add_outlined),
            label: const Text('Add note'),
          ),
          if (snapshot.connectionState != ConnectionState.done)
            const LinearProgressIndicator()
          else if (snapshot.hasError)
            TextButton(
              onPressed: _reload,
              child: const Text('Could not load notes · Retry'),
            )
          else if (notes.isEmpty)
            const Panel(child: Text('No notes yet.')),
          for (final note in notes)
            Panel(
              child: ListTile(
                title: Text(note.model),
                subtitle: note.text.isEmpty ? null : Text(note.text),
                trailing: IconButton(
                  tooltip: 'Remove note',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _saving ? null : () => _remove(note.id),
                ),
              ),
            ),
        ],
      );
    },
  );
}
