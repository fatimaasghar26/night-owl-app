import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/theme.dart';

/// Press-and-hold emergency button. Holding for [holdDuration] fires
/// [onTriggered]; a quick tap only explains how to use it, which prevents
/// accidental alerts from a pocket. While idle the button gently pulses so it
/// is easy to find.
class SosButton extends StatefulWidget {
  final VoidCallback onTriggered;
  final double size;
  final Duration holdDuration;

  const SosButton({
    super.key,
    required this.onTriggered,
    this.size = 72,
    this.holdDuration = const Duration(milliseconds: 1200),
  });

  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton> with TickerProviderStateMixin {
  late final AnimationController _hold =
      AnimationController(vsync: this, duration: widget.holdDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            HapticFeedback.heavyImpact();
            _hold.reset();
            widget.onTriggered();
          }
        });

  /// Idle "breathing" animation: 0 → 1 → 0, repeating.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animationsOff = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (animationsOff) {
      _pulse.stop();
      _pulse.value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _hold.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return Semantics(
      button: true,
      label: 'SOS emergency button. Press and hold to alert your trusted contacts.',
      child: GestureDetector(
        onTap: () => ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Press and hold the SOS button to send an alert.'),
            ),
          ),
        onLongPressStart: (_) {
          HapticFeedback.mediumImpact();
          _hold.forward();
        },
        onLongPressEnd: (_) {
          if (_hold.status != AnimationStatus.completed) _hold.reverse();
        },
        child: AnimatedBuilder(
          animation: Listenable.merge([_hold, _pulse]),
          builder: (context, _) {
            // The pulse fades out while the button is being held.
            final pulse =
                Curves.easeInOut.transform(_pulse.value) * (1 - _hold.value);
            return Transform.scale(
              scale: 1 + 0.06 * pulse,
              child: SizedBox(
                width: size,
                height: size,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.danger,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.danger.withValues(
                              alpha: 0.45 + 0.4 * _hold.value - 0.1 * pulse,
                            ),
                            blurRadius: 18 + 18 * _hold.value + 10 * pulse,
                            spreadRadius: 2 + 6 * _hold.value + 4 * pulse,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: size - 6,
                      height: size - 6,
                      child: CircularProgressIndicator(
                        value: _hold.value,
                        strokeWidth: 4,
                        color: Colors.white,
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                    Text(
                      'SOS',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: size * 0.26,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
