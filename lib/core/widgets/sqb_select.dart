import 'package:flutter/material.dart';

class SqbSelect<T> extends StatelessWidget {
  const SqbSelect({
    super.key,
    this.validator,
    this.initialValue,
    this.value,
    this.compact = false,
    this.isExpanded = true,
    this.style,
    this.decoration = const InputDecoration(),
    this.hint,
    required this.items,
    required this.onChanged,
  });
  final FormFieldValidator<T>? validator;
  final T? initialValue, value;
  final bool compact, isExpanded;
  final TextStyle? style;
  final InputDecoration decoration;
  final Widget? hint;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  @override
  Widget build(BuildContext context) {
    final selected = items
        .where((item) => item.value == (value ?? initialValue))
        .firstOrNull;
    final enabled = onChanged != null && items.isNotEmpty;
    final colors = Theme.of(context).colorScheme;
    return FormField<T>(
      initialValue: value ?? initialValue,
      validator: validator,
      builder: (field) => LayoutBuilder(
        builder: (context, box) {
          final width = compact ? null : box.maxWidth;
          return MenuAnchor(
            crossAxisUnconstrained: false,
            style: MenuStyle(
              alignment: AlignmentDirectional.bottomStart,
              backgroundColor: WidgetStatePropertyAll(
                colors.surfaceContainerHigh,
              ),
              side: WidgetStatePropertyAll(
                BorderSide(color: colors.outlineVariant),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              fixedSize: width == null
                  ? null
                  : WidgetStatePropertyAll(Size(width, double.infinity)),
            ),
            menuChildren: [
              for (final item in items)
                MenuItemButton(
                  onPressed: enabled && item.enabled
                      ? () {
                          field.didChange(item.value);
                          onChanged!(item.value);
                        }
                      : null,
                  trailingIcon: item == selected
                      ? const Icon(Icons.check, size: 18)
                      : null,
                  child: DefaultTextStyle.merge(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                    child: item.child,
                  ),
                ),
            ],
            builder: (context, controller, _) {
              final row = Row(
                mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  Flexible(
                    fit: compact ? FlexFit.loose : FlexFit.tight,
                    child: DefaultTextStyle.merge(
                      style: style ?? Theme.of(context).textTheme.bodyLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: selected?.child ?? hint ?? const SizedBox.shrink(),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              );
              return InkWell(
                onTap: !enabled
                    ? null
                    : () async {
                        if (controller.isOpen) {
                          controller.close();
                          return;
                        }
                        FocusScope.of(context).unfocus();
                        final render = context.findRenderObject() as RenderBox;
                        if (!compact &&
                            render.localToGlobal(Offset.zero).dy +
                                    render.size.height +
                                    150 >
                                MediaQuery.sizeOf(context).height) {
                          await Scrollable.ensureVisible(
                            context,
                            alignment: .2,
                            duration: const Duration(milliseconds: 150),
                          );
                        }
                        if (context.mounted) controller.open();
                      },
                child: compact
                    ? row
                    : InputDecorator(
                        isEmpty: selected == null,
                        decoration: decoration.copyWith(
                          enabled: enabled,
                          errorText: field.errorText,
                        ),
                        child: row,
                      ),
              );
            },
          );
        },
      ),
    );
  }
}
