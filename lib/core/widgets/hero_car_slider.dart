import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../constants/api_endpoints.dart';
import '../services/login_hero_cache_service.dart';

/// Auto-playing car slider for the login hero (#1, #6): a swipeable
/// [PageView] over 3 remotely updatable hPanel car PNGs (`login-hero-1..3.png`)
/// cached on local disk at app launch, with bundled asset fallback.
/// The timer is cancelled in [dispose]; widget tests must wrap teardown
/// in `tester.runAsync` (see AGENTS.md).
class HeroCarSlider extends StatefulWidget {
  const HeroCarSlider({super.key, this.height = 110});

  final double height;

  static const List<String> slides = LoginHeroCacheService.fallbackAssets;

  @override
  State<HeroCarSlider> createState() => _HeroCarSliderState();
}

class _HeroCarSliderState extends State<HeroCarSlider> {
  final _controller = PageController();
  Timer? _timer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_page + 1) % HeroCarSlider.slides.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildSlideImage(int index, File? cachedFile, int rev) {
    final fallbackAsset = HeroCarSlider.slides[index];
    Widget fallback() => Image.asset(
          fallbackAsset,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );

    if (kIsWeb) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          ApiEndpoints.loginHeroUrls[index],
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => fallback(),
        ),
      );
    }

    if (cachedFile != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          cachedFile,
          key: ValueKey('hero_file_${index}_$rev'),
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => fallback(),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: fallback(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cache = LoginHeroCacheService.instance;
    return ValueListenableBuilder<int>(
      valueListenable: cache.revision,
      builder: (context, rev, _) {
        return ValueListenableBuilder<List<File?>>(
          valueListenable: cache.cachedFiles,
          builder: (context, files, __) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: widget.height,
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: HeroCarSlider.slides.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, i) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: _buildSlideImage(
                        i,
                        i < files.length ? files[i] : null,
                        rev,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    HeroCarSlider.slides.length,
                    (i) => Container(
                      width: _page == i ? 16 : 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: _page == i
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
