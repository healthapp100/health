import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import 'admin_widgets.dart';

/// The minimum a staff screen needs to name a patient — never the whole profile.
class PatientSummary {
  final String id;
  final String? fullName;
  final String? phone;
  final String? email;
  const PatientSummary({required this.id, this.fullName, this.phone, this.email});

  factory PatientSummary.fromJson(Map<String, dynamic> json) => PatientSummary(
        id: json['id'] as String,
        fullName: json['full_name'] as String?,
        phone: json['phone'] as String?,
        email: json['email'] as String?,
      );

  String get displayName => fullName ?? phone ?? email ?? 'Patient';
  String get contactLine => [phone, email].whereType<String>().join(' · ');
}

/// Looks patients up by name/phone/email. Row-level security decides who can be found: admins and
/// lab staff see every patient, a doctor or nutritionist only patients they already care for.
Future<List<PatientSummary>> searchPatients(WidgetRef ref, String query) async {
  // `,` `(` `)` are PostgREST filter syntax and `%` `*` are wildcards — drop them so a typed
  // search can never alter the filter itself.
  final safe = query.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();
  final client = ref.read(supabaseClientProvider);
  var request = client.from('profiles').select('id, full_name, phone, email').eq('role', 'patient');
  if (safe.isNotEmpty) {
    request = request.or('full_name.ilike.%$safe%,phone.ilike.%$safe%,email.ilike.%$safe%');
  }
  final rows = await request.order('full_name', ascending: true).limit(25);
  return (rows as List<dynamic>)
      .map((r) => PatientSummary.fromJson(r as Map<String, dynamic>))
      .toList();
}

/// Modal search-and-pick sheet. Returns the chosen patient, or null if dismissed.
Future<PatientSummary?> showPatientPicker(BuildContext context) {
  return showModalBottomSheet<PatientSummary>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => const _PatientPickerSheet(),
  );
}

class _PatientPickerSheet extends ConsumerStatefulWidget {
  const _PatientPickerSheet();

  @override
  ConsumerState<_PatientPickerSheet> createState() => _PatientPickerSheetState();
}

class _PatientPickerSheetState extends ConsumerState<_PatientPickerSheet> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<PatientSummary> _results = const [];
  bool _loading = true;
  Object? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(value));
  }

  Future<void> _search(String query) async {
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await searchPatients(ref, query);
      // Ignore a slow response that a newer keystroke has already superseded.
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Choose a patient', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            SearchField(controller: _controller, autofocus: true, onChanged: _onChanged),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const LoadingState()
                  : _error != null
                      ? ErrorState(
                          message: humanizeError(_error),
                          onRetry: () => _search(_controller.text),
                        )
                      : _results.isEmpty
                          ? const EmptyState(
                              icon: Icons.person_search_outlined,
                              title: 'No matching patients',
                              subtitle: 'Try a different name, phone or email.',
                            )
                          : SingleChildScrollView(
                              child: RuledList(
                                children: [
                                  for (final patient in _results)
                                    RuledRow(
                                      title: patient.displayName,
                                      subtitle:
                                          patient.contactLine.isEmpty ? null : patient.contactLine,
                                      onTap: () => Navigator.of(context).pop(patient),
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
}
