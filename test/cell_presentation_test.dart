import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:budowa_group/cell_presentation.dart';
import 'package:budowa_group/sheet_presentation.dart';
import 'package:budowa_group/work_hours_sort.dart';

void main() {
  test('server colors follow row identity and column even after sorting', () {
    final a = ['A','Так'];
    final b = ['B','Ні'];
    final styles = SheetCellStyles.fromPage([a,b], [
      [['#FFF8E0','#000000'],['#FFFFFF','#000000']],
      [['#E06666','#FFFFFF'],['#E06666','#000000']]
    ]);
    expect(styles.at(b,0)?.background, const Color(0xFFE06666));
    expect(styles.at(b,0)?.foreground, Colors.white);
    expect(styles.at(a,0)?.background, const Color(0xFFFFF8E0));
  });
  test('active first, alphabetical within each status, original row identity', () {
    final a = ['Ярослав','','','Так'];
    final b = ['Андрій','','','Ні'];
    final c = ['Ігор','','','Так'];
    final d = ['Artur','','','Ні'];
    final ordered = activeFirst([a,b,c,d],3);
    expect(ordered, [c,a,d,b]);
    expect(identical(ordered[0],c), isTrue);
  });
  test('filter worker names show active first and historical employees last', () {
    final records=[['18.08.2026','Андрій'],['18.08.2026','Ігор'],['18.08.2026','Ярослав']];
    expect(workHoursFilterKeys(records,WorkHoursSort.worker,employeeActive:{'Андрій':false,'Ігор':true,'Ярослав':true}),['Ігор','Ярослав','Андрій']);
    expect(groupWorkHours(records,WorkHoursSort.worker,employeeActive:{'Андрій':false}) .map((g)=>g.label).toList(),['Ігор','Ярослав','Андрій']);
  });
  test('verified fallback uses individual original cell colors not card color', () {
    final row = ['18.08.2026','A','Lomyanki KWGF','08:00','19:00','','11,00','','','','','','','-12,00 zł',''];
    final palette = SheetPresentation.snapshot;
    expect(fallbackCellStyle('hours','Робочі години',row,0,palette).background, const Color(0xFFFFF8E0));
    expect(fallbackCellStyle('hours','Робочі години',row,2,palette).background, const Color(0xFF9FC5E8));
    expect(fallbackCellStyle('hours','Робочі години',row,10,palette).background, const Color(0xFF9FC5E8));
    expect(fallbackCellStyle('hours','Робочі години',row,6,palette).background, const Color(0xFFF3CCDA));
    expect(fallbackCellStyle('hours','Робочі години',row,13,palette).background, const Color(0xFFF4C6C6));
    expect(fallbackCellStyle('hours','Працівники',['A','','','Ні'],0,palette).background,const Color(0xFFE06666));
  });
}
