import 'package:flutter/material.dart';
import '../../../../core/widgets/feature_unavailable_dialog.dart';
import '../../../../core/widgets/liquid_glass.dart';
import '../../../../core/widgets/unpam_app_logo.dart';
import '../../../../theme/app_theme.dart';
import '../../../academic/domain/models/satu_unpam_app_model.dart';
import '../../../academic/presentation/screens/academic_hub_screen.dart';
import '../../../academic/presentation/screens/satu_unpam_hub_screen.dart';
import '../../../mentari/presentation/screens/mentari_home_screen.dart';

@immutable
class UnpamWebPortalItem {
  final String code;
  final String name;
  final String title;
  final String url;
  final IconData icon;
  final Color color;

  const UnpamWebPortalItem({
    required this.code,
    required this.name,
    required this.title,
    required this.url,
    required this.icon,
    required this.color,
  });

  String? get assetLogoPath => UnpamAppLogo.pathForCode(code);
}

/// Launcher ekosistem Satu UNPAM — membuka layar penuh native [SatuUnpamHubScreen]
/// dengan 9 aplikasi resmi dari `/api/apps`, pencarian, filter kategori, dan sesi perangkat.
class UnpamWebAppsSheet extends StatelessWidget {
  final ValueChanged<int>? onSwitchTab;

  const UnpamWebAppsSheet({super.key, this.onSwitchTab});

  static final List<UnpamWebPortalItem> portals = SatuUnpamAppItem.defaultApps
      .map(
        (app) => UnpamWebPortalItem(
          code: app.code,
          name: app.name,
          title: app.name,
          url: app.link,
          icon: app.fallbackIcon,
          color: app.accentColor,
        ),
      )
      .toList(growable: false);

  static Future<void> show(
    BuildContext context, {
    ValueChanged<int>? onSwitchTab,
  }) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SatuUnpamHubScreen(onSwitchTab: onSwitchTab),
      ),
    );
  }

  void _openPortal(BuildContext context, UnpamWebPortalItem portal) {
    if (portal.code == 'myunpam') {
      Navigator.pop(context);
      if (onSwitchTab != null) {
        onSwitchTab!(4);
      } else {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => LiquidGlassScaffold(
              appBar: AppBar(title: const Text('My UNPAM')),
              body: const AcademicHubScreen(isEmbedded: false),
            ),
          ),
        );
      }
      return;
    }

    if (portal.code == 'elearning') {
      Navigator.pop(context);
      if (onSwitchTab != null) {
        onSwitchTab!(3);
      } else {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const LiquidGlassScaffold(
              body: MentariHomeScreen(),
            ),
          ),
        );
      }
      return;
    }

    FeatureUnavailableDialog.show(context, featureName: portal.name);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Layanan Kampus UNPAM',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: colors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Buka langsung portal resmi UNPAM dari dalam aplikasi.',
              style: TextStyle(fontSize: 12.5, color: colors.textMuted),
            ),
            const SizedBox(height: 18),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: portals.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 14,
                crossAxisSpacing: 10,
                childAspectRatio: 0.76,
              ),
              itemBuilder: (ctx, idx) {
                final portal = portals[idx];
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _openPortal(ctx, portal),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      UnpamAppLogo(
                        assetPath: portal.assetLogoPath,
                        fallbackIcon: portal.icon,
                        fallbackColor: portal.color,
                        size: 54,
                        padding: 8,
                        borderRadius: 16,
                      ),
                      const SizedBox(height: 7),
                      Text(
                        portal.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
