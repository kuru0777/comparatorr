import 'package:flutter/widgets.dart';

/// Phosphor Icons (MIT), kalın çizgi. Yalnızca kullanılan simgeler tanımlıdır;
/// derleme sırasında yazı tipinin kalanı atılır.
abstract final class Ph {
  static const _bold = 'PhosphorBold';
  static const _fill = 'PhosphorFill';

  static const reconcile = IconData(0xe750, fontFamily: _bold);
  static const reconcileFill = IconData(0xe750, fontFamily: _fill);
  static const compare = IconData(0xe546, fontFamily: _bold);
  static const compareFill = IconData(0xe546, fontFamily: _fill);
  static const settings = IconData(0xe272, fontFamily: _bold);
  static const settingsFill = IconData(0xe272, fontFamily: _fill);
  static const help = IconData(0xe3e8, fontFamily: _bold);
  static const helpFill = IconData(0xe3e8, fontFamily: _fill);

  static const pdf = IconData(0xe702, fontFamily: _bold);
  static const excel = IconData(0xeb22, fontFamily: _bold);
  static const csv = IconData(0xeb1c, fontFamily: _bold);
  static const image = IconData(0xea24, fontFamily: _bold);
  static const text = IconData(0xe23a, fontFamily: _bold);

  static const folder = IconData(0xe256, fontFamily: _bold);
  static const export = IconData(0xeaf0, fontFamily: _bold);
  static const save = IconData(0xe248, fontFamily: _bold);
  static const copy = IconData(0xe1ca, fontFamily: _bold);
  static const swap = IconData(0xe83c, fontFamily: _bold);
  static const search = IconData(0xe30c, fontFamily: _bold);
  static const link = IconData(0xe2e6, fontFamily: _bold);
  static const unlink = IconData(0xe2e8, fontFamily: _bold);
  static const undo = IconData(0xe038, fontFamily: _bold);
  static const restart = IconData(0xe094, fontFamily: _bold);
  static const go = IconData(0xe06c, fontFamily: _bold);
  static const up = IconData(0xe08e, fontFamily: _bold);
  static const down = IconData(0xe03e, fontFamily: _bold);
  static const caretDown = IconData(0xe136, fontFamily: _bold);
  static const plus = IconData(0xe3d4, fontFamily: _bold);
  static const minus = IconData(0xe32a, fontFamily: _bold);
  static const check = IconData(0xe182, fontFamily: _bold);
  static const close = IconData(0xe4f6, fontFamily: _bold);
  static const warning = IconData(0xe4e0, fontFamily: _fill);
  static const ok = IconData(0xe184, fontFamily: _fill);
  static const scan = IconData(0xebb6, fontFamily: _bold);
  static const hint = IconData(0xe2dc, fontFamily: _fill);
  static const sun = IconData(0xe472, fontFamily: _bold);
  static const moon = IconData(0xe330, fontFamily: _bold);
  static const monitor = IconData(0xe32e, fontFamily: _bold);
  static const shield = IconData(0xe40c, fontFamily: _fill);

  static const hash = IconData(0xe2a2, fontFamily: _bold);
  static const calendar = IconData(0xe10a, fontFamily: _bold);
  static const sum = IconData(0xe31e, fontFamily: _bold);
  static const notEqual = IconData(0xeda6, fontFamily: _bold);
  static const hand = IconData(0xe29a, fontFamily: _bold);
  static const opening = IconData(0xe0e6, fontFamily: _bold);
}
