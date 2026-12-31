import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'theme.dart';

/// Sayfanın karbon mavisi üst bölümü. Sol menüyle birleşip L çizer; büyük
/// başlık her ekranda aynı yerde durur.
class Masthead extends StatelessWidget {
  final Widget child;
  final double bottomPadding;

  const Masthead({super.key, required this.child, this.bottomPadding = 28});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Inks.carbon,
    padding: EdgeInsets.fromLTRB(36, 30, 36, bottomPadding),
    child: child,
  );
}

/// Uygulamanın düğmesi. [stub] sarı ana eylem, [ink] zemin üstünde çerçeveli,
/// [onCarbon] mavi bölümde çerçeveli.
enum ButtonTone { stub, ink, onCarbon, quiet }

class InkButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final ButtonTone tone;
  final bool large;
  final String? tooltip;

  const InkButton(
    this.label, {
    super.key,
    this.icon,
    required this.onPressed,
    this.tone = ButtonTone.ink,
    this.large = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    final disabled = onPressed == null;
    final (bg, fg, border) = switch (tone) {
      ButtonTone.stub => (Inks.stub, Inks.onStub, Inks.stub),
      ButtonTone.ink => (ink.ours, ink.accent, ink.accent),
      ButtonTone.onCarbon => (Colors.transparent, Inks.onCarbon, Inks.onCarbonMuted),
      ButtonTone.quiet => (Colors.transparent, ink.accent, Colors.transparent),
    };
    final hover = switch (tone) {
      ButtonTone.stub => const Color(0xFFFFE973),
      ButtonTone.ink => ink.oursTint,
      ButtonTone.onCarbon => Inks.carbonDeep,
      ButtonTone.quiet => ink.accent.withValues(alpha: 0.1),
    };
    final button = TextButton(
      onPressed: onPressed,
      style: ButtonStyle(
        animationDuration: const Duration(milliseconds: 90),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered) && !disabled ? hover : bg,
        ),
        foregroundColor: WidgetStatePropertyAll(fg),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        textStyle: WidgetStatePropertyAll(large ? Type.title(size: 18) : Type.strong()),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: large ? 26 : 14, vertical: large ? 20 : 13),
        ),
        shape: WidgetStateProperty.resolveWith(
          (s) => RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(
              color: s.contains(WidgetState.focused)
                  ? (tone == ButtonTone.onCarbon || tone == ButtonTone.stub ? Colors.white : ink.text)
                  : border,
              width: s.contains(WidgetState.focused) ? 2.5 : 1.5,
            ),
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: large ? 22 : 18), SizedBox(width: large ? 12 : 9)],
          Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
    final faded = AnimatedOpacity(
      opacity: disabled ? 0.45 : 1,
      duration: const Duration(milliseconds: 120),
      child: button,
    );
    return tooltip == null ? faded : Tooltip(message: tooltip, child: faded);
  }
}

class SquareIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  const SquareIconButton(this.icon, {super.key, required this.tooltip, required this.onPressed, this.color});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 18),
      color: color ?? ink.accent,
      disabledColor: (color ?? ink.muted).withValues(alpha: 0.4),
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
        minimumSize: const WidgetStatePropertyAll(Size(38, 38)),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
    );
  }
}

/// Sayı seçici: klavyeyle yazmak yerine eksi/artı. Sınır dışına çıkılamaz.
class StepperField extends StatelessWidget {
  final String label;
  final String Function(int) format;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  const StepperField({
    super.key,
    required this.label,
    required this.format,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Type.small(color: ink.muted)),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: ink.ours,
            border: Border.all(color: ink.line, width: 1.5),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SquareIconButton(
                Ph.minus,
                tooltip: 'Azalt',
                onPressed: value > min ? () => onChanged(value - 1) : null,
              ),
              SizedBox(
                width: 76,
                child: Text(
                  format(value),
                  textAlign: TextAlign.center,
                  style: Type.strong(color: ink.text),
                ),
              ),
              SquareIconButton(
                Ph.plus,
                tooltip: 'Artır',
                onPressed: value < max ? () => onChanged(value + 1) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Dosya seçme fişi. Taraf rengi kâğıdın kendisidir.
class FileSlip extends StatelessWidget {
  final String title;
  final String hint;
  final String? path;
  final Color paper;
  final Color edge;
  final VoidCallback? onPick;
  final String shortcut;

  const FileSlip({
    super.key,
    required this.title,
    required this.hint,
    required this.path,
    required this.paper,
    required this.edge,
    required this.onPick,
    required this.shortcut,
  });

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    final p = path;
    return Material(
      color: paper,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onPick,
        child: Container(
          constraints: const BoxConstraints(minHeight: 232),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: edge, width: 10)),
          ),
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Type.title(color: ink.text, size: 24)),
              const SizedBox(height: 20),
              const Spacer(),
              if (p == null)
                Text(hint, style: Type.body(color: ink.muted))
              else
                Row(
                  children: [
                    Icon(fileIcon(p), size: 34, color: ink.accent),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        p.split(RegExp(r'[\\/]')).last,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Type.strong(color: ink.text, size: 17),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 18),
              Row(
                children: [
                  InkButton(p == null ? 'Dosya seç' : 'Değiştir', icon: Ph.folder, onPressed: onPick),
                  const SizedBox(width: 12),
                  Text(shortcut, style: Type.small(color: ink.muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Yan yana iki fiş ve aralarındaki yer değiştirme düğmesi.
class SlipPair extends StatelessWidget {
  final Widget left;
  final Widget right;
  final VoidCallback? onSwap;
  const SlipPair({super.key, required this.left, required this.right, required this.onSwap});

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        SizedBox(
          width: 64,
          child: Center(
            child: IconButton(
              onPressed: onSwap,
              tooltip: 'Dosyaların yerini değiştir',
              icon: const Icon(Ph.swap, size: 20),
              color: Inks.onStub,
              disabledColor: Inks.onStub.withValues(alpha: 0.35),
              style: const ButtonStyle(
                backgroundColor: WidgetStatePropertyAll(Inks.stub),
                fixedSize: WidgetStatePropertyAll(Size(44, 44)),
              ),
            ),
          ),
        ),
        Expanded(child: right),
      ],
    ),
  );
}

IconData fileIcon(String path) => switch (path.toLowerCase().split('.').last) {
  'pdf' => Ph.pdf,
  'xlsx' || 'xlsm' => Ph.excel,
  'csv' || 'tsv' => Ph.csv,
  'txt' => Ph.text,
  _ => Ph.image,
};

/// Sonuç kaşesi. Mutabakat mektubuna basılan mühür gibi hafif eğik durur.
class Stamp extends StatelessWidget {
  final String text;
  final Color color;
  const Stamp(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -0.055,
    child: Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 3),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1.2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(text, style: Type.display(color: color, size: 24).copyWith(letterSpacing: 0.6)),
      ),
    ),
  );
}

/// Zemin üstünde uyarı. Sebep ve yapılacak iş tek cümlede durur.
class NoticeBar extends StatelessWidget {
  final String text;
  final bool danger;
  final Widget? action;
  const NoticeBar(this.text, {super.key, this.danger = false, this.action});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: danger ? ink.theirsTint : Inks.stub,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Icon(Ph.warning, size: 20, color: danger ? ink.danger : Inks.onStub),
          const SizedBox(width: 12),
          Expanded(
            child: SelectableText(text, style: Type.body(color: danger ? ink.text : Inks.onStub)),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Uzun iş sürerken gösterilen bant; vazgeçilebilir.
class ProgressPanel extends StatelessWidget {
  final String text;
  final VoidCallback onCancel;
  const ProgressPanel({super.key, required this.text, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final ink = Inks.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: Type.strong(color: ink.text, size: 16),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(minHeight: 6, color: ink.accent, backgroundColor: ink.line),
            ],
          ),
        ),
        const SizedBox(width: 24),
        InkButton('Vazgeç', icon: Ph.close, onPressed: onCancel),
      ],
    );
  }
}

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 560,
        backgroundColor: Inks.onStub,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        content: Text(message, style: Type.body(color: Colors.white)),
      ),
    );
}
