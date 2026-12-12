import 'dart:async';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';

import '../../focus/focusable_button.dart';
import '../../focus/focusable_text_field.dart';
import '../../focus/key_event_utils.dart';
import '../../i18n/strings.g.dart';
import '../../library/scrapers/server_metadata_provider.dart';
import '../../session/app_session_controller.dart';
import '../../session/app_session_models.dart';
import '../../theme/mono_tokens.dart';
import '../../theme/v3_surfaces.dart';
import '../../widgets/app_icon.dart';

class SelfHostedLoginScreen extends StatefulWidget {
  const SelfHostedLoginScreen({super.key, this.onSignedIn, this.onBusyChanged});
  final VoidCallback? onSignedIn;
  final ValueChanged<bool>? onBusyChanged;

  static const String defaultServerUrl = ServerMetadataProvider.defaultOfficialMetadataUrl;

  @override
  State<SelfHostedLoginScreen> createState() => _SelfHostedLoginScreenState();
}

class _SelfHostedLoginScreenState extends State<SelfHostedLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _inviteCodeController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  bool _isRegisterMode = false;
  bool _obscurePassword = true;
  bool _testing = false;
  bool _submitting = false;
  SelfHostedServerBootstrap? _probedBootstrap;
  ({bool ok, String message})? _probeStatus;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_testConnection());
    });
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _inviteCodeController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String _localizeAuthError(SelfHostedAuthException e) => switch (e.kind) {
    SelfHostedAuthErrorKind.invalidUrl => t.session.errInvalidUrl,
    SelfHostedAuthErrorKind.uninitializedServer => t.session.errUninitializedServer,
    SelfHostedAuthErrorKind.invalidCredentials => t.session.errInvalidCredentials,
    SelfHostedAuthErrorKind.network => t.session.errNetwork(error: e.message),
    SelfHostedAuthErrorKind.serverError => t.session.errServer(error: e.message),
    SelfHostedAuthErrorKind.registrationClosed => t.session.errRegistrationClosed,
    SelfHostedAuthErrorKind.invalidInvite => t.session.errInvalidInvite,
    SelfHostedAuthErrorKind.accountExists => t.session.errAccountExists,
  };

  Future<void> _testConnection() async {
    if (_testing || _submitting) return;
    const rawUrl = SelfHostedLoginScreen.defaultServerUrl;
    final session = context.read<AppSessionController?>();
    if (session == null) return;

    setState(() {
      _testing = true;
      _probeStatus = null;
      _errorMessage = null;
    });

    try {
      final info = await session.probeSelfHostedServer(rawUrl);
      if (!mounted) return;
      _probedBootstrap = info;
      if (!info.initialized) {
        setState(() {
          _probeStatus = (ok: false, message: t.session.errUninitializedServer);
        });
      } else {
        final msg = info.serverName.isNotEmpty
            ? t.session.serverConnected(name: info.serverName)
            : t.session.serverConnectedUnnamed;
        setState(() {
          if (!info.allowsRegistration) _isRegisterMode = false;
          _probeStatus = (ok: true, message: msg);
        });
      }
    } on SelfHostedAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _probeStatus = (ok: false, message: _localizeAuthError(e));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _probeStatus = (ok: false, message: t.session.errNetwork(error: '$e'));
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    final session = context.read<AppSessionController?>();
    if (session == null) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    widget.onBusyChanged?.call(true);
    try {
      if (_isRegisterMode) {
        final email = _emailController.text.trim();
        await session.registerSelfHosted(
          serverUrl: SelfHostedLoginScreen.defaultServerUrl,
          username: _usernameController.text.trim(),
          password: _passwordController.text,
          email: email.isEmpty ? null : email,
          inviteCode: _inviteCodeController.text.trim(),
          bootstrap: _probedBootstrap,
        );
        if (mounted && email.isNotEmpty && _probedBootstrap?.emailEnabled == true) {
          await _showEmailVerificationDialog(session);
        }
      } else {
        await session.loginSelfHosted(
          serverUrl: SelfHostedLoginScreen.defaultServerUrl,
          username: _usernameController.text.trim(),
          password: _passwordController.text,
          bootstrap: _probedBootstrap,
        );
      }
      if (!mounted) return;
      if (widget.onSignedIn != null) {
        widget.onSignedIn!();
      } else {
        Navigator.of(context).pop(true);
      }
    } on SelfHostedAuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = _localizeAuthError(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = t.session.errNetwork(error: '$e'));
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  String _localizeEmailError(Object e) {
    if (e is SelfHostedAuthException) {
      return switch (e.statusCode) {
        429 => '操作过于频繁，请稍后再试',
        400 => '验证码无效或已过期',
        503 => '服务器暂未配置邮件发送，请联系管理员',
        _ => e.message,
      };
    }
    return '$e';
  }

  Future<void> _showEmailVerificationDialog(AppSessionController session) async {
    final codeController = TextEditingController();
    var busy = false;
    var resending = false;
    String? error;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('验证邮箱'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('验证码已发送到你的邮箱，15 分钟内有效。也可以稍后验证。'),
              const SizedBox(height: 12),
              TextField(
                controller: codeController,
                enabled: !busy,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: '6 位验证码', border: OutlineInputBorder()),
              ),
              if (error != null)
                Text(error!, style: TextStyle(color: Theme.of(dialogContext).colorScheme.error)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy || resending
                  ? null
                  : () async {
                      setDialogState(() {
                        resending = true;
                        error = null;
                      });
                      try {
                        await session.sendSelfHostedEmailCode();
                        if (dialogContext.mounted) {
                          setDialogState(() => error = null);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(content: Text('验证码已重新发送')),
                          );
                        }
                      } catch (e) {
                        if (dialogContext.mounted) setDialogState(() => error = _localizeEmailError(e));
                      } finally {
                        if (dialogContext.mounted) setDialogState(() => resending = false);
                      }
                    },
              child: Text(resending ? '发送中…' : '重新发送'),
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('稍后验证'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await session.verifySelfHostedEmail(codeController.text);
                        if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                      } catch (e) {
                        if (dialogContext.mounted) {
                          setDialogState(() {
                            error = _localizeEmailError(e);
                            busy = false;
                          });
                        }
                      }
                    },
              child: Text(busy ? '验证中…' : '验证'),
            ),
          ],
        ),
      ),
    );
    codeController.dispose();
  }

  Future<void> _showForgotPasswordDialog(AppSessionController session) async {
    final emailController = TextEditingController();
    final codeController = TextEditingController();
    final newPasswordController = TextEditingController();
    var step = 0;
    var busy = false;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(step == 0 ? '找回密码' : '设置新密码'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (step == 0) ...[
                const Text('输入注册时使用的邮箱，我们会发送验证码。'),
                const SizedBox(height: 12),
                TextField(
                  controller: emailController,
                  enabled: !busy,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: '邮箱', border: OutlineInputBorder()),
                ),
              ] else ...[
                Text('验证码已发送到 ${emailController.text.trim()}。'),
                const SizedBox(height: 12),
                TextField(
                  controller: codeController,
                  enabled: !busy,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(labelText: '6 位验证码', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: newPasswordController,
                  enabled: !busy,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: '新密码（至少 8 位）', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(dialogContext).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '注意：重置密码后，服务器上已加密的媒体库数据将无法解密，需重新登录并重新同步。',
                    style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                      color: Theme.of(dialogContext).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(error!, style: TextStyle(color: Theme.of(dialogContext).colorScheme.error)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            if (step == 1)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        setDialogState(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          await session.requestSelfHostedPasswordReset(
                            serverUrl: SelfHostedLoginScreen.defaultServerUrl,
                            email: emailController.text,
                          );
                          if (dialogContext.mounted) setDialogState(() => error = null);
                        } catch (e) {
                          if (dialogContext.mounted) setDialogState(() => error = _localizeEmailError(e));
                        } finally {
                          if (dialogContext.mounted) setDialogState(() => busy = false);
                        }
                      },
                child: const Text('重新发送'),
              ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final email = emailController.text.trim();
                      if (step == 0) {
                        if (email.isEmpty || !email.contains('@')) {
                          setDialogState(() => error = '请输入有效的邮箱地址');
                          return;
                        }
                        setDialogState(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          await session.requestSelfHostedPasswordReset(
                            serverUrl: SelfHostedLoginScreen.defaultServerUrl,
                            email: email,
                          );
                          if (dialogContext.mounted) {
                            setDialogState(() {
                              step = 1;
                              busy = false;
                            });
                          }
                        } catch (e) {
                          if (dialogContext.mounted) {
                            setDialogState(() {
                              error = _localizeEmailError(e);
                              busy = false;
                            });
                          }
                        }
                        return;
                      }
                      if (codeController.text.trim().length != 6) {
                        setDialogState(() => error = '请输入 6 位验证码');
                        return;
                      }
                      if (newPasswordController.text.length < 8) {
                        setDialogState(() => error = '新密码至少需要 8 位字符');
                        return;
                      }
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await session.resetSelfHostedPassword(
                          serverUrl: SelfHostedLoginScreen.defaultServerUrl,
                          email: email,
                          code: codeController.text,
                          newPassword: newPasswordController.text,
                        );
                        if (mounted && dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('密码已重置，请使用新密码登录')),
                          );
                        }
                      } catch (e) {
                        if (dialogContext.mounted) {
                          setDialogState(() {
                            error = _localizeEmailError(e);
                            busy = false;
                          });
                        }
                      }
                    },
              child: Text(
                busy ? '请稍候…' : (step == 0 ? '发送验证码' : '重置密码'),
              ),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    codeController.dispose();
    newPasswordController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_probeStatus case final status?) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: status.ok ? colorScheme.primaryContainer : colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (status.ok ? colorScheme.primary : colorScheme.error).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      AppIcon(
                        status.ok ? Symbols.check_circle_rounded : Symbols.error_outline_rounded,
                        size: 18,
                        color: status.ok ? colorScheme.onPrimaryContainer : colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status.message,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: status.ok ? colorScheme.onPrimaryContainer : colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_probedBootstrap?.allowsRegistration != false) ...[
                const SizedBox(height: 14),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment<bool>(value: false, label: Text(t.session.signInButton)),
                    const ButtonSegment<bool>(value: true, label: Text('注册账号')),
                  ],
                  selected: {_isRegisterMode},
                  onSelectionChanged: _submitting
                      ? null
                      : (sel) => setState(() {
                          _isRegisterMode = sel.first;
                          _errorMessage = null;
                        }),
                ),
              ] else ...[
                const SizedBox(height: 10),
                Text(
                  t.session.errRegistrationClosed,
                  style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 16),
              FocusableTextFormField(
                controller: _usernameController,
                autofocus: true,
                enabled: !_submitting,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: t.session.usernameLabel,
                  prefixIcon: const AppIcon(Symbols.person_rounded),
                  border: const OutlineInputBorder(),
                ),
                validator: (value) => (value == null || value.trim().isEmpty) ? t.session.errRequiredField : null,
              ),
              const SizedBox(height: 14),
              FocusableTextFormField(
                controller: _passwordController,
                enabled: !_submitting,
                obscureText: _obscurePassword,
                textInputAction: _isRegisterMode ? TextInputAction.next : TextInputAction.done,
                onFieldSubmitted: _isRegisterMode ? null : (_) => unawaited(_submit()),
                decoration: InputDecoration(
                  labelText: t.session.passwordLabel,
                  prefixIcon: const AppIcon(Symbols.lock_rounded),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    icon: AppIcon(_obscurePassword ? Symbols.visibility_rounded : Symbols.visibility_off_rounded),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) return t.session.errRequiredField;
                  if (_isRegisterMode && value.length < 8) return '密码至少需要 8 位字符';
                  return null;
                },
              ),
              if (_isRegisterMode && _probedBootstrap?.emailEnabled == true) ...[
                const SizedBox(height: 14),
                FocusableTextFormField(
                  controller: _emailController,
                  enabled: !_submitting,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: '邮箱（可选，用于找回密码）',
                    prefixIcon: const AppIcon(Symbols.mail_rounded),
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    if (email.isEmpty) return null;
                    if (!email.contains('@') || !email.contains('.')) return '请输入有效的邮箱地址';
                    return null;
                  },
                ),
              ],
              if (_isRegisterMode && (_probedBootstrap == null || _probedBootstrap!.requiresInviteCode)) ...[
                const SizedBox(height: 14),
                FocusableTextFormField(
                  controller: _inviteCodeController,
                  enabled: !_submitting,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => unawaited(_submit()),
                  decoration: InputDecoration(
                    labelText: _probedBootstrap?.requiresInviteCode == true ? '邀请码（必填）' : '邀请码（如服务器要求）',
                    prefixIcon: const AppIcon(Symbols.confirmation_number_rounded),
                    border: const OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (_isRegisterMode &&
                        _probedBootstrap?.requiresInviteCode == true &&
                        (value == null || value.trim().isEmpty)) {
                      return t.session.errRequiredField;
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 12),
              Text(
                '登录 DSplay 后在自己的设备间同步片库和观看记录。',
                style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
              ),
              if (!_isRegisterMode && _probedBootstrap?.emailEnabled == true) ...[
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _submitting
                        ? null
                        : () {
                            final session = context.read<AppSessionController?>();
                            if (session != null) unawaited(_showForgotPasswordDialog(session));
                          },
                    child: const Text('忘记密码？'),
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colorScheme.error.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onErrorContainer),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FocusableButton(
                onPressed: _submitting ? null : () => unawaited(_submit()),
                child: FilledButton(
                  onPressed: _submitting ? null : () => unawaited(_submit()),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: _submitting
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(_isRegisterMode ? '注册并登录' : t.session.signInButton),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (widget.onSignedIn != null) return form;
    final tTokens = maybeTokens(context);
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) => handleBackKeyNavigation(context, event),
      child: Scaffold(
        appBar: AppBar(title: Text(t.session.signInButton)),
        body: Stack(
          fit: StackFit.expand,
          children: [
            const V3AmbientGlow(alignment: Alignment(0, -0.65), radius: 0.95, opacity: 0.14),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Container(
                  decoration: BoxDecoration(
                    color: tTokens?.surface ?? colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tTokens?.glassBorder ?? colorScheme.outlineVariant),
                  ),
                  child: form,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
