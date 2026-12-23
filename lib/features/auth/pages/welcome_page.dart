import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import 'package:my_smart_app/core/services/portal_session.dart';
import 'package:my_smart_app/core/theme/app_colors.dart';
import 'package:my_smart_app/core/widgets/portal_ui.dart';
import 'package:my_smart_app/features/auth/pages/about_app_page.dart';
import 'package:my_smart_app/features/auth/pages/login_page.dart';
import 'package:my_smart_app/features/auth/pages/phone_otp_login_page.dart';
import 'package:my_smart_app/features/settings/pages/app_support_page.dart';
import 'package:my_smart_app/features/settings/pages/privacy_policy_page.dart';
import 'package:my_smart_app/core/l10n/l10n.dart';

/// ═════════════════════════════════════════════════════════════
///  صفحة الترحيب — أول ما يظهر قبل تسجيل الدخول
///  اختيار نوع الدخول: مالك / مستأجر / صاحب مهنة
/// ═════════════════════════════════════════════════════════════
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key});

  void _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: appTextDirection,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light
            .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: Colors.white,
          body: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header()),
              SliverFillRemaining(
                hasScrollBody: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: kPortalFormWidth),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 36, 24, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            RoleOptionCard(
                              emoji: '🏠',
                              title: 'مالك عقار أو مكتب',
                              subtitle:
                                  'إدارة العقارات، المصروفات، وتأجير الوحدات',
                              onTap: () => _push(context, const LoginPage()),
                            ),
                            const SizedBox(height: 22),
                            RoleOptionCard(
                              emoji: '🔑',
                              title: 'دخول كمستأجر',
                              subtitle: 'متابعة العقود، الدفعات، وطلبات الصيانة',
                              onTap: () => _push(
                                context,
                                const PhoneOtpLoginPage(
                                    role: PortalRole.tenant),
                              ),
                            ),
                            const SizedBox(height: 22),
                            RoleOptionCard(
                              emoji: '🛠️',
                              title: 'دخول كصاحب مهنة',
                              subtitle:
                                  'استقبال طلبات الصيانة وإدارة المهام الفنية',
                              onTap: () => _push(
                                context,
                                const PhoneOtpLoginPage(
                                    role: PortalRole.professional),
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(height: 28),
                            _footer(context),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navyDark, AppColors.navyGradientEnd],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 42),
          child: Column(
            children: [
              // اختيار اللغة: عربي / English / Français
              const Align(
                alignment: AlignmentDirectional.centerEnd,
                child: LanguageChip(),
              ),
              const SizedBox(height: 8),
              const Text(
                'مرحباً بكم',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 29,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'منصتك لإدارة العقارات والإيجارات والخدمات',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footer(BuildContext context) {
    Widget link(String label, Widget page) => PortalTextLink(
          label,
          fontSize: 12.5,
          color: AppColors.textMuted,
          onTap: () => _push(context, page),
        );
    const dot = Text('·', style: TextStyle(color: AppColors.textHint));
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        link('عن التطبيق', const AboutAppPage()),
        dot,
        link('الدعم الفني', const AppSupportPage()),
        dot,
        link('سياسة الخصوصية', const PrivacyPolicyPage()),
      ],
    );
  }
}
