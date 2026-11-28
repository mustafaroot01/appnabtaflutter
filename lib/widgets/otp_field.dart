import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/theme.dart';

/// حقل إدخال رمز تحقق أنيق (رقم واحد بكل خانة).
class OtpField extends StatefulWidget {
  final int length;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  const OtpField({super.key, this.length = 6, required this.onChanged, this.onCompleted});

  @override
  State<OtpField> createState() => _OtpFieldState();
}

class _OtpFieldState extends State<OtpField> {
  late final TextEditingController _ctrl = TextEditingController();
  late final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // حقل مخفي يلتقط الإدخال
        Opacity(
          opacity: 0,
          child: TextField(
            controller: _ctrl,
            focusNode: _focus,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(widget.length),
            ],
            onChanged: (v) {
              setState(() {});
              widget.onChanged(v);
              if (v.length == widget.length) widget.onCompleted?.call(v);
            },
          ),
        ),
        GestureDetector(
          onTap: () => _focus.requestFocus(),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.length, (i) {
                final filled = i < _ctrl.text.length;
                final active = i == _ctrl.text.length && _focus.hasFocus;
                return Container(
                  width: 44,
                  height: 54,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: filled ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.08) : context.c.surfaceAlt,
                    borderRadius: BorderRadius.circular(kRadius),
                    border: Border.all(
                      color: active || filled ? Theme.of(context).colorScheme.primary : context.c.border,
                      width: active ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    filled ? _ctrl.text[i] : '',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}
