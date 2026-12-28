import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/household_service.dart';
import '../widgets/common.dart';

/// Create a household, or join one with an invite code.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.uid, required this.service});

  final String uid;
  final HouseholdService service;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _household = TextEditingController();
  final _code = TextEditingController();
  bool _joining = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _household.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (_joining) {
        await widget.service.join(
          uid: widget.uid,
          code: _code.text,
          memberName: _name.text.trim(),
        );
      } else {
        await widget.service.create(
          uid: widget.uid,
          householdName: _household.text.trim(),
          memberName: _name.text.trim(),
        );
      }
    } on InvalidInviteCode {
      if (mounted) showMessage(context, 'No household has that invite code.');
    } catch (_) {
      if (mounted) {
        showMessage(context, 'That did not work. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;

  @override
  Widget build(BuildContext context) => FormPage(
    appBar: AppBar(
      title: const Text('Your household'),
      actions: [
        TextButton(
          onPressed: () => FirebaseAuth.instance.signOut(),
          child: const Text('Sign out'),
        ),
      ],
    ),
    children: [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('Start new')),
          ButtonSegment(value: true, label: Text('Join')),
        ],
        selected: {_joining},
        onSelectionChanged: (s) => setState(() => _joining = s.first),
      ),
      const SizedBox(height: 24),
      Form(
        key: _form,
        child: Column(
          children: [
            TextFormField(
              controller: _name,
              maxLength: 30,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Your name'),
              validator: _required,
            ),
            const SizedBox(height: 12),
            if (_joining)
              TextFormField(
                key: const ValueKey('code'),
                controller: _code,
                maxLength: 8,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Invite code'),
                validator: _required,
              )
            else
              TextFormField(
                key: const ValueKey('household'),
                controller: _household,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Household name'),
                validator: _required,
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_joining ? 'Join household' : 'Create household'),
      ),
    ],
  );
}
