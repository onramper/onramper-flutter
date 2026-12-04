// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:onramper_flutter/onramper_flutter.dart';

import '../app/demo_controller.dart';
import '../config/environments.dart';
import '../logging/log_file_store.dart';
import '../logging/log_settings.dart';
import '../logging/share_log_file.dart';
import '../platform/ios_diagnostics.dart';
import '../platform/session_token_store.dart';
import '../theme/demo_theme.dart';
import '../utils/format.dart';
import '../widgets/demo_card.dart';
import '../widgets/demo_field.dart';
import '../widgets/diagnostics_card.dart';
import '../widgets/event_log_card.dart';
import '../widgets/segmented.dart';
import '../widgets/sheet_header.dart';
import '../widgets/switch_row.dart';
import '../widgets/spaced.dart';

/// RN `SettingsSheet`.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.demo,
    required this.logSettings,
    required this.logStore,
    required this.shareFile,
  });

  final DemoController demo;
  final LogSettings logSettings;
  final LogFileStore logStore;
  final ShareLogFile shareFile;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  bool _clearing = false;
  String? _clearError;
  bool _applying = false;
  late final _email =
      TextEditingController(text: widget.demo.trustedLoginEmail);
  final _token = TextEditingController();
  late DemoEnvironment _tokenTarget = widget.demo.environment;
  final _savedTokens = <DemoEnvironment, String?>{};
  bool _savingToken = false;
  String? _tokenError;
  String _sdkVersion = '…';
  IosAppIdentifiers? _ids;

  @override
  void initState() {
    super.initState();
    OnramperClient.sdkVersion().then(
      (v) => mounted ? setState(() => _sdkVersion = v) : null,
      onError: (Object _) => mounted ? setState(() => _sdkVersion = '?') : null,
    );
    IosDiagnostics.readAppIdentifiers().then(
      (ids) => mounted ? setState(() => _ids = ids) : null,
      onError: (Object _) => mounted
          ? setState(() => _ids =
              const IosAppIdentifiers(bundleId: 'unknown', teamId: 'unknown'))
          : null,
    );
    _refreshTokens();
  }

  @override
  void dispose() {
    _email.dispose();
    _token.dispose();
    super.dispose();
  }

  /// The Keychain isn't observable, so the rows read this snapshot.
  Future<void> _refreshTokens() async {
    for (final e in DemoEnvironment.values) {
      String? token;
      try {
        token = await widget.demo.savedSessionToken(e);
      } catch (_) {
        token = null;
      }
      if (mounted) setState(() => _savedTokens[e] = token);
    }
  }

  String _tokenStatus(DemoEnvironment e) {
    final saved = _savedTokens[e];
    if (saved != null) return 'Saved · ${maskToken(saved)}';
    final builtIn = widget.demo.builtInSessionToken(e);
    return builtIn.isEmpty ? 'Not set' : 'Built in · ${maskToken(builtIn)}';
  }

  /// A blank [token] removes the saved one.
  Future<void> _setToken(String token) async {
    if (_savingToken) return;
    setState(() {
      _savingToken = true;
      _tokenError = null;
    });
    try {
      await widget.demo.setSessionToken(_tokenTarget, token);
      _token.clear();
    } catch (e) {
      final d = describeError(e);
      if (mounted) setState(() => _tokenError = d.message);
    } finally {
      await _refreshTokens();
      if (mounted) setState(() => _savingToken = false);
    }
  }

  Future<void> _applyTrustedLogin() async {
    setState(() => _applying = true);
    try {
      await widget.demo.applyTrustedLoginEmail(_email.text);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Future<void> _clearSessions() async {
    setState(() {
      _clearing = true;
      _clearError = null;
    });
    try {
      await widget.demo.clearLocalSessions();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      final d = describeError(e);
      if (mounted) setState(() => _clearError = '${d.code} — ${d.message}');
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = DemoTheme.of(context);
    final demo = widget.demo;
    return ListenableBuilder(
      listenable: demo,
      builder: (context, _) => Column(children: [
        SheetHeader(title: 'Settings', onClose: () => Navigator.pop(context)),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: spaced(16, [
                DemoCard(
                  title: 'Environment',
                  footer:
                      'Switching signs out, then re-initializes the SDK against the '
                      'selected environment.',
                  children: [
                    Segmented<DemoEnvironment>(
                      options: [
                        for (final e in DemoEnvironment.values)
                          SegmentOption(e, e.label),
                      ],
                      value: demo.environment,
                      disabled: demo.isSwitching,
                      onChanged: demo.switchEnvironment,
                    ),
                    if (demo.isSwitching)
                      Row(
                          children: spaced(8, [
                        SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(p.accent)),
                        ),
                        Text('Switching environment…',
                            style: TextStyle(color: p.textSecondary)),
                      ])),
                  ],
                ),
                DemoCard(
                  title: 'Session endpoint tokens',
                  footer: 'Bearer token for the demo session endpoint. The '
                      'app has one built in; it is rotated, so when the '
                      'session fails with "token rejected", paste the current '
                      'value here. A saved token is '
                      'tried first, then the built-in one. It is kept in this '
                      'device\'s Keychain, and Clear local sessions keeps it. '
                      'Changing the active environment\'s token signs out '
                      'and re-initializes.',
                  children: [
                    for (final e in DemoEnvironment.values)
                      _infoRow(p, e.label, _tokenStatus(e)),
                    Segmented<DemoEnvironment>(
                      options: [
                        for (final e in DemoEnvironment.values)
                          SegmentOption(e, e.label),
                      ],
                      value: _tokenTarget,
                      onChanged: (e) => setState(() {
                        _tokenTarget = e;
                        _tokenError = null;
                      }),
                    ),
                    DemoField(
                      controller: _token,
                      placeholder: 'Paste token',
                      mono: true,
                      obscure: true,
                      semanticsLabel: 'Session endpoint token',
                    ),
                    _button(
                        p,
                        _tokenTarget == demo.environment
                            ? 'Save & restart session'
                            : 'Save',
                        p.accent,
                        busy: _savingToken, onTap: () {
                      if (_token.text.trim().isEmpty) {
                        setState(() => _tokenError = 'Paste a token first.');
                      } else {
                        _setToken(_token.text);
                      }
                    }),
                    if (_savedTokens[_tokenTarget] != null)
                      _button(p, 'Remove token', p.danger,
                          busy: _savingToken, onTap: () => _setToken('')),
                    if (_tokenError != null)
                      Text(_tokenError!, style: TextStyle(color: p.danger)),
                  ],
                ),
                DemoCard(
                  title: 'Stripe Link sign-in',
                  footer: 'Order of the Link sign-in in the Stripe checkout. '
                      'Partner follows Onramper\'s setting; the others force '
                      'one order for testing.',
                  children: [
                    Segmented<StripeLinkSignIn?>(
                      options: const [
                        SegmentOption(null, 'Partner'),
                        SegmentOption(
                            StripeLinkSignIn.beforePayment, 'Link first'),
                        SegmentOption(
                            StripeLinkSignIn.afterPayment, 'Apple Pay first'),
                      ],
                      value: demo.stripeLinkSignIn,
                      onChanged: demo.setStripeLinkSignIn,
                    ),
                  ],
                ),
                DemoCard(
                  title: 'Trusted partner login',
                  footer: 'Mints the demo session with this email as '
                      'user.email, so the SDK signs that user in to '
                      'OnramperID without the email code. Applying signs out '
                      'and re-initializes. Leave blank to turn it off.',
                  children: [
                    DemoField(
                      controller: _email,
                      placeholder: 'name@example.com',
                      keyboardType: TextInputType.emailAddress,
                      semanticsLabel: 'Trusted login email',
                    ),
                    _button(p, 'Apply & restart session', p.accent,
                        busy: _applying, onTap: _applyTrustedLogin),
                    Text(
                        'Result: ${demo.trustedLoginEmail.isEmpty ? 'off' : demo.trustedLogin?.name ?? '…'}',
                        style: TextStyle(color: p.textSecondary)),
                  ],
                ),
                DemoCard(
                  footer: 'Signs out of OnramperID, resets checkout state, and '
                      're-initializes with a fresh demo session.',
                  children: [
                    _button(p, 'Clear local sessions', p.danger,
                        busy: _clearing, onTap: _clearSessions),
                    if (_clearError != null)
                      Text(_clearError!, style: TextStyle(color: p.danger)),
                  ],
                ),
                DemoCard(
                  title: 'Appearance',
                  footer: 'Re-initializes the SDK with the matching theme.',
                  children: [
                    SwitchRow(
                      label: 'Dark mode',
                      value: demo.isDark,
                      onChanged: demo.setDarkMode,
                    ),
                  ],
                ),
                DiagnosticsCard(
                  settings: widget.logSettings,
                  store: widget.logStore,
                  share: widget.shareFile,
                ),
                EventLogCard(log: demo.eventLog),
                DemoCard(title: 'About', children: [
                  for (final (label, value) in [
                    ('Library', OnramperClient.wrapperVersion),
                    ('OnramperSDK', _sdkVersion),
                    ('Environment', demo.environment.label),
                    ('Bundle ID', _ids?.bundleId ?? '…'),
                    ('Team ID', _ids?.teamId ?? '…'),
                  ])
                    _infoRow(p, label, value),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _infoRow(DemoPalette p, String label, String value) =>
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: TextStyle(color: p.textSecondary)),
        Flexible(
          child: Text(value,
              textAlign: TextAlign.end, style: TextStyle(color: p.text)),
        ),
      ]);

  Widget _button(DemoPalette p, String label, Color color,
          {required bool busy, required VoidCallback onTap}) =>
      Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: busy ? null : onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.faded(0.15),
              borderRadius: BorderRadius.circular(DemoRadius.button),
            ),
            child: busy
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator.adaptive(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(color)))
                : Text(label,
                    style: TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
          ),
        ),
      );
}
