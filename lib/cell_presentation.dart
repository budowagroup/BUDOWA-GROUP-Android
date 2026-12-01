import 'package:flutter/material.dart';
import 'sheet_presentation.dart';
import 'work_hours_sort.dart' show compareSortNames;

class SheetCellStyle {
  final Color background, foreground;
  const SheetCellStyle(this.background, [this.foreground = Colors.black]);
}

/// Identity keyed: sorting or filtering does not detach colors from records.
class SheetCellStyles {
  static final _hexColor = RegExp(r'^#[0-9a-fA-F]{6}$');
  final Map<List<String>, List<SheetCellStyle>> _rows = Map.identity();
  SheetCellStyles();
  factory SheetCellStyles.fromPage(List<List<String>> rows, Object? raw) =>
      SheetCellStyles()..addPage(rows, raw);
  bool addPage(List<List<String>> rows, Object? raw) {
    if (raw is! List || raw.length != rows.length) return false;
    final parsed = <List<SheetCellStyle>>[];
    Color? color(Object? hex) => hex is String &&
        _hexColor.hasMatch(hex)
      ? Color(0xFF000000 | int.parse(hex.substring(1),radix:16)) : null;
    for (var i=0;i<rows.length;i++) {
      final line=raw[i];
      if (line is! List || line.length != rows[i].length) return false;
      final styles=<SheetCellStyle>[];
      for (final pair in line) {
        if (pair is! List || pair.length!=2) return false;
        final bg=color(pair[0]), fg=color(pair[1]);
        if(bg==null || fg==null) return false;
        styles.add(SheetCellStyle(bg,fg));
      }
      parsed.add(styles);
    }
    for(var i=0;i<rows.length;i++) { _rows[rows[i]]=parsed[i]; }
    return true;
  }
  SheetCellStyle? at(List<String> row,int column) {
    final styles=_rows[row];
    return styles!=null && column>=0 && column<styles.length ? styles[column] : null;
  }
}

String valueAt(List<String> row,int column) =>
    column >= 0 && column < row.length ? row[column].trim() : '';

List<List<String>> activeFirst(List<List<String>> records,int statusColumn) {
  final result=records.where((r)=>valueAt(r,0).isNotEmpty).toList();
  result.sort((a,b){
    final activeA=valueAt(a,statusColumn)=='Так';
    final activeB=valueAt(b,statusColumn)=='Так';
    if(activeA!=activeB) return activeA ? -1 : 1;
    return compareSortNames(valueAt(a,0),valueAt(b,0));
  });
  return result;
}

const _cream=Color(0xFFFFF8E0), _lightGreen=Color(0xFFE8F6E8);
const _positive=Color(0xFFD1EAD1), _negative=Color(0xFFF4C6C6);
const _inactive=Color(0xFFE06666), _inactiveSite=Color(0xFF9EC4E8);
const _yellow=Color(0xFFFFF2CC), _income=Color(0xFFD9EAD3);
const _panelIncome=Color(0xFFB6D7A8), _panelBalance=Color(0xFFD9D2E9);
const _expense=Color(0xFFFCE5CD), _white=Colors.white;

double? _number(String value) {
  var cleaned=value.replaceAll(RegExp(r'[^0-9.,-]'),'');
  if(cleaned.contains(',') && cleaned.contains('.')) {
    cleaned=cleaned.lastIndexOf(',')>cleaned.lastIndexOf('.')
      ? cleaned.replaceAll('.','').replaceAll(',','.')
      : cleaned.replaceAll(',','');
  } else { cleaned=cleaned.replaceAll(',','.'); }
  return double.tryParse(cleaned);
}
Color _balance(String value,Color fallback) {
  final n=_number(value);
  return n==null || n==0 ? fallback : n>0 ? _positive : _negative;
}

/// Original spreadsheet formatting verified on 30.11.2026. Used only when
/// the deployed API does not yet return effective per-cell styles.
SheetCellStyle fallbackCellStyle(String book,String tab,List<String> row,int col,
    SheetPresentation palette,{int? physicalRow,Map<String,bool> employeeActive=const {}}) {
  Color bg=_white, fg=Colors.black;
  final value=valueAt(row,col);
  if(book=='hours') {
    switch(tab) {
      case 'Робочі години':
        bg=const [0,1,3,4,14].contains(col) ? _cream :
          const [6,7,8].contains(col) ? _lightGreen : _white;
        if(const [2,9,10,11,12].contains(col)) bg=palette.objectColor(valueAt(row,2));
        if(col==6 && (_number(value)??0)>10) bg=const Color(0xFFF3CCDA);
        if(col==13) bg=_balance(value,_lightGreen);
        break;
      case 'Працівники':
        bg=col<5 && valueAt(row,3)=='Ні' ? _inactive : _cream;
        break;
      case 'Обʼєкти':
        bg=col<4 && valueAt(row,2)=='Ні' ? _inactiveSite : palette.objectColor(col==4?value:valueAt(row,0));
        break;
      case 'Розрахунок':
        bg=employeeActive[valueAt(row,0)]==false ? _inactive :
          const ['Микола','Юрій'].contains(valueAt(row,0)) ? const Color(0xFFFFD966) :
          col>0 && col%6==0 ? _balance(value,_lightGreen) : _lightGreen;
        break;
    }
  } else {
    switch(tab) {
      case 'Операції':
        bg=valueAt(row,4)=='Надходження' ? palette.operationColor('Надходження') : _white;
        if(col==0) bg=_income;
        if(col==3 && valueAt(row,4)=='Витрати') bg=_yellow;
        if(col==7 && value.isNotEmpty) bg=palette.objectColor(value);
        break;
      case 'Закупівельники':
        bg=const [_white,_income,_expense,_yellow][col.clamp(0,3).toInt()];
        if(col==0) bg=palette.financeColor(2,value);
        break;
      case 'Довідники':
        bg=col==1 ? palette.objectColor(value) : palette.financeColor(6,value);
        break;
      case 'Панель':
        if(physicalRow!=null && physicalRow>=3 && physicalRow<=6) {
          if(col==1) bg=const [_panelIncome,_expense,Color(0xFFCFE2F3),Color(0xFFEAD1DC)][physicalRow-3];
          if(col==2) fg=const [Color(0xFF38761D),Color(0xFFB45F06),Color(0xFF0000FF),Color(0xFFFF00FF)][physicalRow-3];
        } else if(physicalRow!=null && physicalRow>=8 && physicalRow<=14) {
          if(col==1||col==2) bg=palette.objectColor(valueAt(row,1));
          if(col==3) bg=_yellow;
          if(col==4) bg=_panelIncome;
          if(col==5) bg=_panelBalance;
        } else if(physicalRow!=null && physicalRow>=17) {
          if(col==1 && value=='РАХУНОК ФІРМОВИЙ') bg=const Color(0xFFC9DAF8);
          if(col==2) bg=_panelIncome;
          if(col==3) bg=_yellow;
          if(col==4) bg=_panelBalance;
        }
        break;
    }
  }
  return SheetCellStyle(bg,fg);
}

/// Uniform cell tile: no Material tint or opacity changes the original color.
class SheetCell extends StatelessWidget {
  final String value;
  final SheetCellStyle style;
  final bool bold;
  final double fontSize;
  const SheetCell({super.key,required this.value,required this.style,this.bold=false,this.fontSize=14});
  @override
  Widget build(BuildContext context)=>Container(
    width:double.infinity,
    color:style.background,
    padding:const EdgeInsets.symmetric(horizontal:8,vertical:5),
    child:SelectableText(value.isEmpty?'—':value,
      style:TextStyle(color:style.foreground,fontSize:fontSize,fontWeight:bold?FontWeight.w700:FontWeight.normal)),
  );
}

