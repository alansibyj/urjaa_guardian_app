import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String _kContactsCacheKey = 'urjaa_emergency_contacts_v1';
const String _kPendingSyncKey = 'urjaa_emergency_contacts_pending_sync_v1';

class EmergencyContact {
  final int slot;
  final String name;
  final String phone;
  final String relationship;
  final bool sendSms;
  final bool makeCall;

  const EmergencyContact({
    required this.slot,
    required this.name,
    required this.phone,
    this.relationship = '',
    this.sendSms = true,
    this.makeCall = true,
  });

  Map<String, dynamic> toJson() => {
        'slot': slot,
        'name': name,
        'phone': phone,
        'relationship': relationship,
        'send_sms': sendSms,
        'make_call': makeCall,
      };

  factory EmergencyContact.fromJson(Map<String, dynamic> j) => EmergencyContact(
        slot: (j['slot'] as num).toInt(),
        name: (j['name'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        relationship: (j['relationship'] ?? '').toString(),
        sendSms: j['send_sms'] != false,
        makeCall: j['make_call'] != false,
      );
}

String? normalizeE164(String raw) {
  var cleaned = raw.trim().replaceAll(RegExp(r'[\s\-().]'), '');
  if (cleaned.startsWith('00')) {
    cleaned = '+${cleaned.substring(2)}';
  }
  final inLocal = RegExp(r'^[6-9]\d{9}$');
  final inE164 = RegExp(r'^\+91[6-9]\d{9}$');
  final generalE164 = RegExp(r'^\+[1-9]\d{6,14}$');

  if (cleaned.startsWith('+')) {
    if (cleaned.startsWith('+91')) {
      return inE164.hasMatch(cleaned) ? cleaned : null;
    }
    return generalE164.hasMatch(cleaned) ? cleaned : null;
  }
  if (inLocal.hasMatch(cleaned)) return '+91$cleaned';
  if (cleaned.length == 11 && cleaned.startsWith('0') && inLocal.hasMatch(cleaned.substring(1))) {
    return '+91${cleaned.substring(1)}';
  }
  if (cleaned.length == 12 && cleaned.startsWith('91') && inLocal.hasMatch(cleaned.substring(2))) {
    return '+$cleaned';
  }
  return null;
}

class EmergencyContactsState {
  final List<EmergencyContact> contacts;
  final bool pendingSync;
  final bool loaded;

  const EmergencyContactsState({
    this.contacts = const [],
    this.pendingSync = false,
    this.loaded = false,
  });

  EmergencyContactsState copyWith({
    List<EmergencyContact>? contacts,
    bool? pendingSync,
    bool? loaded,
  }) =>
      EmergencyContactsState(
        contacts: contacts ?? this.contacts,
        pendingSync: pendingSync ?? this.pendingSync,
        loaded: loaded ?? this.loaded,
      );
}

class EmergencyContactsNotifier extends Notifier<EmergencyContactsState> {
  final _prefs = SharedPreferencesAsync();

  @override
  EmergencyContactsState build() => const EmergencyContactsState();

  Future<void> loadLocal() async {
    try {
      final raw = await _prefs.getString(_kContactsCacheKey);
      final pending = await _prefs.getBool(_kPendingSyncKey) ?? false;
      final list = raw == null
          ? const <EmergencyContact>[]
          : (jsonDecode(raw) as List)
              .map((e) => EmergencyContact.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
      state = EmergencyContactsState(contacts: list, pendingSync: pending, loaded: true);
    } catch (_) {
      state = state.copyWith(loaded: true);
    }
  }

  Future<void> saveLocal(List<EmergencyContact> contacts, {required bool pendingSync}) async {
    final sorted = [...contacts]..sort((a, b) => a.slot.compareTo(b.slot));
    await _prefs.setString(_kContactsCacheKey, jsonEncode(sorted.map((c) => c.toJson()).toList()));
    await _prefs.setBool(_kPendingSyncKey, pendingSync);
    state = EmergencyContactsState(contacts: sorted, pendingSync: pendingSync, loaded: true);
  }
}

final emergencyContactsProvider =
    NotifierProvider<EmergencyContactsNotifier, EmergencyContactsState>(
  EmergencyContactsNotifier.new,
);

class EmergencyContactsPage extends ConsumerStatefulWidget {
  final String backendUrl;
  final String? authToken;

  const EmergencyContactsPage({
    super.key,
    required this.backendUrl,
    this.authToken,
  });

  @override
  ConsumerState<EmergencyContactsPage> createState() => _EmergencyContactsPageState();
}

class _EmergencyContactsPageState extends ConsumerState<EmergencyContactsPage> {
  static const _accent = Color(0xFF18181B);

  late final List<TextEditingController> _nameCtrls;
  late final List<TextEditingController> _phoneCtrls;
  late final List<TextEditingController> _relCtrls;
  final List<bool> _smsFlags = [true, true, true];
  final List<bool> _callFlags = [true, true, true];
  final List<String?> _slotErrors = [null, null, null];

  bool _initializing = true;
  bool _saving = false;
  String? _statusMessage;
  bool _statusIsError = false;

  String get _base => widget.backendUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if ((widget.authToken ?? '').trim().isNotEmpty)
          'Authorization': 'Bearer ${widget.authToken!.trim()}',
      };

  @override
  void initState() {
    super.initState();
    _nameCtrls = List.generate(3, (_) => TextEditingController());
    _phoneCtrls = List.generate(3, (_) => TextEditingController());
    _relCtrls = List.generate(3, (_) => TextEditingController());
    _bootstrap();
  }

  @override
  void dispose() {
    for (final c in [..._nameCtrls, ..._phoneCtrls, ..._relCtrls]) {
      c.dispose();
    }
    super.dispose();
  }

  void _applyContactsToForm(List<EmergencyContact> contacts) {
    for (var i = 0; i < 3; i++) {
      _nameCtrls[i].clear();
      _phoneCtrls[i].clear();
      _relCtrls[i].clear();
      _smsFlags[i] = true;
      _callFlags[i] = true;
      _slotErrors[i] = null;
    }
    for (final c in contacts) {
      final idx = c.slot - 1;
      if (idx < 0 || idx > 2) continue;
      _nameCtrls[idx].text = c.name;
      _phoneCtrls[idx].text = c.phone;
      _relCtrls[idx].text = c.relationship;
      _smsFlags[idx] = c.sendSms;
      _callFlags[idx] = c.makeCall;
    }
  }

  String _safeErrorDetail(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['detail'] != null) {
        final d = decoded['detail'];
        if (d is List && d.isNotEmpty && d.first is Map) {
          return (d.first['msg'] ?? fallback).toString();
        }
        return d.toString();
      }
    } catch (_) {}
    return fallback;
  }

  Future<void> _bootstrap() async {
    final notifier = ref.read(emergencyContactsProvider.notifier);
    await notifier.loadLocal();
    final local = ref.read(emergencyContactsProvider);
    if (local.contacts.isNotEmpty) {
      _applyContactsToForm(local.contacts);
    }
    if (!local.pendingSync) {
      await _pullFromBackend();
    } else if (mounted) {
      setState(() {
        _statusMessage = 'Saved on phone — not synced to Pendant Hub yet.';
        _statusIsError = false;
      });
    }
    if (mounted) setState(() => _initializing = false);
  }

  Future<void> _pullFromBackend() async {
    try {
      final resp = await http
          .get(Uri.parse('$_base/api/settings/emergency-contacts'), headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final raw = (jsonDecode(resp.body)['contacts'] as List?) ?? const [];
        final list = raw
            .map((e) => EmergencyContact.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        await ref.read(emergencyContactsProvider.notifier).saveLocal(list, pendingSync: false);
        _applyContactsToForm(list);
        setState(() {
          _statusMessage = list.isEmpty
              ? 'Add at least 1 emergency number for SMS/call alerts.'
              : 'Synced with Pendant Hub.';
          _statusIsError = false;
        });
      } else {
        setState(() {
          _statusMessage = _safeErrorDetail(resp.body, 'Could not load contacts (${resp.statusCode}).');
          _statusIsError = true;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Pendant Hub unreachable — showing cached numbers.';
        _statusIsError = false;
      });
    }
  }

  List<EmergencyContact>? _validateAndBuildContacts() {
    for (var i = 0; i < 3; i++) {
      _slotErrors[i] = null;
    }
    final built = <EmergencyContact>[];
    final seenPhones = <String, int>{};
    var hasError = false;

    for (var i = 0; i < 3; i++) {
      final name = _nameCtrls[i].text.trim();
      final rawPhone = _phoneCtrls[i].text.trim();
      final rel = _relCtrls[i].text.trim();
      if (name.isEmpty && rawPhone.isEmpty) continue;
      if (name.isEmpty) {
        _slotErrors[i] = 'Enter a name for Contact ${i + 1}.';
        hasError = true;
        continue;
      }
      final normalized = normalizeE164(rawPhone);
      if (normalized == null) {
        _slotErrors[i] = 'Enter a 10-digit Indian mobile number or +<country><number>.';
        hasError = true;
        continue;
      }
      if (seenPhones.containsKey(normalized)) {
        _slotErrors[i] = 'Already entered in Contact ${seenPhones[normalized]}.';
        hasError = true;
        continue;
      }
      if (!_smsFlags[i] && !_callFlags[i]) {
        _slotErrors[i] = 'Enable SMS, Call, or both.';
        hasError = true;
        continue;
      }
      seenPhones[normalized] = i + 1;
      built.add(
        EmergencyContact(
          slot: i + 1,
          name: name,
          phone: normalized,
          relationship: rel,
          sendSms: _smsFlags[i],
          makeCall: _callFlags[i],
        ),
      );
    }

    if (built.isEmpty && !hasError) {
      setState(() {
        _statusMessage = 'Add at least 1 emergency mobile number before saving.';
        _statusIsError = true;
      });
      return null;
    }
    if (hasError) {
      setState(() {
        _statusMessage = 'Fix the highlighted contact slot(s) above.';
        _statusIsError = true;
      });
      return null;
    }
    return built;
  }

  Future<void> _saveAndSync() async {
    final contacts = _validateAndBuildContacts();
    if (contacts == null) return;
    for (final c in contacts) {
      _phoneCtrls[c.slot - 1].text = c.phone;
    }
    setState(() {
      _saving = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    final notifier = ref.read(emergencyContactsProvider.notifier);
    await notifier.saveLocal(contacts, pendingSync: true);
    try {
      final resp = await http
          .put(
            Uri.parse('$_base/api/settings/emergency-contacts'),
            headers: _headers,
            body: jsonEncode({'contacts': contacts.map((c) => c.toJson()).toList()}),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        await notifier.saveLocal(contacts, pendingSync: false);
        setState(() {
          _saving = false;
          _statusMessage = 'Saved on phone and synced to Pendant Hub.';
          _statusIsError = false;
        });
      } else {
        setState(() {
          _saving = false;
          _statusMessage = 'Saved on phone only — ${_safeErrorDetail(resp.body, 'HTTP ${resp.statusCode}')}';
          _statusIsError = true;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _statusMessage = 'Saved on phone only — Pendant Hub unreachable. Tap Sync Now later.';
        _statusIsError = true;
      });
    }
  }

  void _clearSlot(int idx) {
    setState(() {
      _nameCtrls[idx].clear();
      _phoneCtrls[idx].clear();
      _relCtrls[idx].clear();
      _smsFlags[idx] = true;
      _callFlags[idx] = true;
      _slotErrors[idx] = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0E0F12) : const Color(0xFFF6F6F7);
    final surface = isDark ? const Color(0xFF16171B) : Colors.white;
    final ink = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF18181B);
    final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    final hairline = isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final pendingSync = ref.watch(emergencyContactsProvider.select((s) => s.pendingSync));

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        title: Text('Emergency Numbers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
        bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Container(height: 1, color: hairline)),
        actions: [
          if (pendingSync)
            TextButton(
              onPressed: _saving ? null : _saveAndSync,
              child: const Text('Sync Now', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
      body: _initializing
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Text(
                  'Configure up to 3 numbers in priority order. Once synced, the Pendant Hub stores them locally so 4G LTE SMS and call alerts still trigger without your phone.',
                  style: TextStyle(fontSize: 13, color: muted, height: 1.4),
                ),
                const SizedBox(height: 12),
                if (_statusMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: _statusIsError
                          ? const Color(0xFFFEF2F2)
                          : (pendingSync ? const Color(0xFFFFFBEB) : const Color(0xFFF0FDF4)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _statusIsError
                            ? const Color(0xFFFECACA)
                            : (pendingSync ? const Color(0xFFFDE68A) : const Color(0xFFBBF7D0)),
                      ),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        color: _statusIsError
                            ? const Color(0xFF991B1B)
                            : (pendingSync ? const Color(0xFF92400E) : const Color(0xFF166534)),
                      ),
                    ),
                  ),
                for (var i = 0; i < 3; i++)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _slotErrors[i] != null ? const Color(0xFFDC2626) : hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              i == 0 ? 'Contact 1 · Primary' : 'Contact ${i + 1}',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: ink),
                            ),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Clear slot',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.close, size: 17, color: muted),
                              onPressed: () => _clearSlot(i),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _nameCtrls[i],
                          style: TextStyle(fontSize: 13.5, color: ink),
                          decoration: InputDecoration(
                            labelText: 'Full name',
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _phoneCtrls[i],
                          keyboardType: TextInputType.phone,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s()]'))],
                          style: TextStyle(fontSize: 13.5, color: ink),
                          decoration: InputDecoration(
                            labelText: 'Mobile number (10-digit or +91...)',
                            hintText: '+919876543210',
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _relCtrls[i],
                          style: TextStyle(fontSize: 13.5, color: ink),
                          decoration: InputDecoration(
                            labelText: 'Label (optional — e.g. Mom, Guardian)',
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilterChip(
                              label: const Text('SMS Alert', style: TextStyle(fontSize: 12)),
                              selected: _smsFlags[i],
                              visualDensity: VisualDensity.compact,
                              onSelected: (v) => setState(() => _smsFlags[i] = v),
                            ),
                            FilterChip(
                              label: const Text('Voice Call', style: TextStyle(fontSize: 12)),
                              selected: _callFlags[i],
                              visualDensity: VisualDensity.compact,
                              onSelected: (v) => setState(() => _callFlags[i] = v),
                            ),
                          ],
                        ),
                        if (_slotErrors[i] != null) ...[
                          const SizedBox(height: 6),
                          Text(_slotErrors[i]!, style: const TextStyle(fontSize: 11.5, color: Color(0xFFDC2626))),
                        ],
                      ],
                    ),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _saving ? null : _saveAndSync,
                  child: Text(
                    _saving ? 'Saving & Syncing...' : 'Save & Sync to Pendant',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
    );
  }
}
