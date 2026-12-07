import 'features/debts/application/debt_reminder_coordinator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:phone_form_field/phone_form_field.dart';

import 'config/supabase_startup.dart';
import 'features/app_version/domain/app_version_gateway.dart';
import 'features/app_version/domain/app_version_policy.dart';
import 'features/app_version/presentation/app_version_gate.dart';
import 'features/auth/domain/auth_gateway.dart';
import 'features/auth/domain/password_recovery.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'features/daily_ledger/application/opening_gateway.dart';
import 'features/daily_ledger/application/pending_opening_store.dart';
import 'features/audit_trail/domain/audit_trail.dart';
import 'features/broadcasts/domain/broadcast_models.dart';
import 'features/help/domain/help_models.dart';
import 'features/account_removal/domain/account_removal.dart';
import 'features/support/domain/support_models.dart';
import 'features/onboarding/application/onboarding_store.dart';
import 'features/shop_accounts/domain/shop_account_gateway.dart';
import 'features/shop_accounts/domain/shop_image.dart';
import 'features/shop_accounts/domain/shop_sync.dart';
import 'shell/shell_copy.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

class ElDafttarApp extends StatelessWidget {
  const ElDafttarApp({
    super.key,
    this.reminders,
    required this.supabaseStatus,
    required this.themeController,
    this.authGateway,
    this.shopAccountGateway,
    this.openingGateway,
    this.pendingOpeningStore,
    this.onboardingStore,
    this.currentUserId,
    this.recoveryGateway,
    this.syncGateway,
    this.shopImageGateway,
    this.helpGateway,
    this.supportGateway,
    this.accountRemovalGateway,
    this.auditTrailGateway,
    this.broadcastGateway,
    this.appVersionGateway,
    this.appVersion = '1.0.0',
    this.appVersionPlatform,
  });

  final DebtReminderCoordinator? reminders;
  final SupabaseStartupStatus supabaseStatus;
  final ThemeController themeController;
  final AuthGateway? authGateway;
  final ShopAccountGateway? shopAccountGateway;
  final OpeningGateway? openingGateway;
  final PendingOpeningStore? pendingOpeningStore;
  final OnboardingStore? onboardingStore;
  final String? Function()? currentUserId;
  final PasswordRecoveryGateway? recoveryGateway;
  final ShopSyncGateway? syncGateway;
  final ShopImageGateway? shopImageGateway;
  final HelpGateway? helpGateway;
  final SupportGateway? supportGateway;
  final AccountRemovalGateway? accountRemovalGateway;
  final AuditTrailGateway? auditTrailGateway;
  final BroadcastGateway? broadcastGateway;
  final AppVersionGateway? appVersionGateway;
  final String appVersion;
  final AppVersionPlatform? appVersionPlatform;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) {
        return MaterialApp(
          title: ShellCopy.appTitle,
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localeResolutionCallback: (_, _) => const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            ...PhoneFieldLocalization.delegates,
          ],
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: themeController.mode,
          home: AppVersionGate(
            gateway: appVersionGateway,
            currentVersion: appVersion,
            platform: appVersionPlatform,
            onToggleTheme: themeController.toggle,
            child: AuthGate(
              reminders: reminders,
              supabaseStatus: supabaseStatus,
              authGateway: authGateway,
              shopAccountGateway: shopAccountGateway,
              openingGateway: openingGateway,
              pendingOpeningStore: pendingOpeningStore,
              onboardingStore: onboardingStore,
              currentUserId: currentUserId,
              recoveryGateway: recoveryGateway,
              syncGateway: syncGateway,
              shopImageGateway: shopImageGateway,
              helpGateway: helpGateway,
              supportGateway: supportGateway,
              accountRemovalGateway: accountRemovalGateway,
              auditTrailGateway: auditTrailGateway,
              broadcastGateway: broadcastGateway,
              appVersion: appVersion,
              onToggleTheme: themeController.toggle,
            ),
          ),
        );
      },
    );
  }
}
