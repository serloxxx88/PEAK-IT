import 'package:flutter/material.dart';
import '../core/app_colors.dart';

enum WorkoutMarkerStyle {
  dot(10),
  legend(16),
  bar(22),
  halfBar(11);

  const WorkoutMarkerStyle(this.width);
  final double width;
}

class WorkoutMarker extends StatelessWidget {
  const WorkoutMarker({
    required this.planned,
    required this.filled,
    this.style = WorkoutMarkerStyle.dot,
    super.key,
  });

  final bool planned, filled;
  final WorkoutMarkerStyle style;

  Color get color => planned ? AppColors.planWorkout : AppColors.freeWorkout;

  @override
  Widget build(BuildContext context) {
    final dot = style == WorkoutMarkerStyle.dot;
    final split = style == WorkoutMarkerStyle.halfBar;
    const cap = Radius.circular(2);
    return Container(
      width: style.width,
      height: dot ? 10 : 4,
      decoration: BoxDecoration(
        shape: dot ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: dot
            ? null
            : BorderRadius.horizontal(
                left: split && !planned ? Radius.zero : cap,
                right: split && planned ? Radius.zero : cap,
              ),
        color: filled ? color : null,
        border: filled ? null : Border.all(color: color, width: dot ? 1.65 : 1),
      ),
    );
  }
}

class WorkoutTypeLabel extends StatelessWidget {
  const WorkoutTypeLabel({
    required this.planned,
    required this.filled,
    this.legend = false,
    super.key,
  });

  final bool planned, filled, legend;

  @override
  Widget build(BuildContext context) {
    final marker = WorkoutMarker(
      planned: planned,
      filled: filled,
      style: legend ? WorkoutMarkerStyle.legend : WorkoutMarkerStyle.dot,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        marker,
        SizedBox(width: legend ? 6 : 8),
        Flexible(
          child: Text(
            planned ? 'По плану' : 'Свободная',
            style: TextStyle(
              color: legend ? AppColors.caption : marker.color,
              fontSize: 14,
              height: 18 / 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
