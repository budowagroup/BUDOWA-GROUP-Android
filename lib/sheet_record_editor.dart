import 'cell_presentation.dart';
import 'dart:math';
import 'package:flutter/material.dart';

class TestField {
  final int column;
  final String name;
  final String kind;
  final bool required;
  const TestField(this.column, this.name, {this.kind='text', this.required=false});
}

List<TestField> testFields(String book, String tab) {
  if (book == 'hours') {
    switch (tab) {
      case 'Робочі години': return const [
        TestField(0,'Дата',kind:'date',required:true),
        TestField(1,'Працівник',required:true),
        TestField(2,'Об’єкт',required:true),
        TestField(3,'Початок',kind:'time',required:true),
        TestField(5,'Перерва (год)',kind:'number'),
        TestField(4,'Кінець',kind:'time'),
        TestField(9,'Аванс (zł)',kind:'number'),
        TestField(10,'Місяць авансу'),
        TestField(11,'Оплата (zł)',kind:'number'),
        TestField(12,'Місяць оплати'),
        TestField(14,'Примітка')];
      case 'Працівники': return const [
        TestField(0,'Працівник',required:true),
        TestField(1,'Посада'),
        TestField(3,'Активний',kind:'active',required:true),
        TestField(4,'Примітка')];
      case 'Обʼєкти': return const [
        TestField(0,'Об’єкт',required:true),
        TestField(1,'Адреса'),
        TestField(2,'Активний',kind:'active',required:true),
        TestField(3,'Примітка')];
      case 'Історія ставок': return const [
        TestField(0,'Працівник',required:true),
        TestField(1,'Діє від',kind:'date',required:true),
        TestField(2,'Ставка netto/год',kind:'positive',required:true),
        TestField(3,'Примітка')];
    }
  }
  if (book == 'finance') {
    switch (tab) {
      case 'Операції': return const [
        TestField(1,'Дата',kind:'date',required:true),
        TestField(2,'Хто',required:true),
        TestField(3,'Сума (zł)',kind:'positive',required:true),
        TestField(4,'Тип операції',kind:'operation',required:true),
        TestField(5,'Опис'),
        TestField(6,'Категорія'),
        TestField(7,'Об’єкт'),
        TestField(8,'Документ №')];
      case 'Закупівельники': return const [TestField(0,'Ім’я',required:true)];
      case 'Довідники': return const [TestField(0,'Категорія',required:true)];
    }
  }
  return const [];
}

/// Preserve exact display strings for optimistic concurrency checks.
/// The Apps Script backend compares values from getDisplayValues() verbatim.
Map<String, String> expectedEditableFields(
    List<TestField> fields, List<String> original) => {
  for (final field in fields)
    '${field.column}': field.column < original.length ? original[field.column] : '',
};

/// Sorting must never change the physical source row used for UPDATE.
int? sourceSheetRowForRecord(
    List<List<String>> sourceRows, List<int> sheetRowNumbers, List<String> record) {
  final index = sourceRows.indexOf(record);
  if (index < 0 || index >= sheetRowNumbers.length) return null;
  return sheetRowNumbers[index];
}

/// Normalize only valid decimal text and recognized grouping, never strip
/// arbitrary letters from an invalid amount.
String testNumber(String source) {
  var s = source.trim().replaceAll(RegExp('[\\u00a0\\u202f]'), ' ');
  s = s.replaceFirst(RegExp(r'\s*zł$', caseSensitive: false), '').trim();
  if (s.isEmpty) return s;
  if (RegExp(r'^-?\d{1,3}( \d{3})+([.,]\d+)?$').hasMatch(s)) {
    s = s.replaceAll(' ', '');
  }
  if (RegExp(r'^-?\d{1,3}(,\d{3})+\.\d+$').hasMatch(s)) {
    return s.replaceAll(',', '');
  }
  if (RegExp(r'^-?\d{1,3}(\.\d{3})+,\d+$').hasMatch(s)) {
    return s.replaceAll('.', '').replaceAll(',', '.');
  }
  if (RegExp(r'^-?\d+([.,]\d+)?$').hasMatch(s)) {
    return s.replaceAll(',', '.');
  }
  return 'INVALID_AMOUNT';
}

/// UI-only Polish currency formatting; never alter source values or errors.
String displayZloty(String source) {
  final number = double.tryParse(testNumber(source));
  if (number == null || !number.isFinite || number.abs() >= 1e15) return source;
  final parts = number.abs().toStringAsFixed(2).split('.');
  final digits = parts[0];
  final grouped = <String>[];
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.add(' ');
    grouped.add(digits[i]);
  }
  return "${number < 0 ? '-' : ''}${grouped.join()},${parts[1]} zł";
}

/// Preserve a historical reference on UPDATE only. New records use current
/// dropdown values; the server independently rejects changed invalid values.
Map<int, List<String>> retainOriginalReferences(
    String book, String tab, Map<int, List<String>> options, List<String>? original) {
  if (original == null) return options;
  final columns = book == 'hours' && tab == 'Робочі години' ? [1, 2]
      : book == 'hours' && tab == 'Історія ставок' ? [0]
      : book == 'finance' && tab == 'Операції' ? [2, 6, 7] : <int>[];
  final result = Map<int, List<String>>.from(options);
  for (final column in columns) {
    if (column >= original.length || !result.containsKey(column)) continue;
    final previous = original[column].trim();
    if (previous.isNotEmpty && !result[column]!.contains(previous)) {
      result[column] = [...result[column]!, previous];
    }
  }
  return result;
}
/// Parse only real calendar dates, accepting the sheet and API date formats.
DateTime? parseRecordDate(String raw) {
  final value = raw.trim();
  final dotted = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(value);
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (dotted == null && iso == null) return null;
  final year = int.parse(dotted != null ? dotted[3]! : iso![1]!);
  final month = int.parse(dotted != null ? dotted[2]! : iso![2]!);
  final day = int.parse(dotted != null ? dotted[1]! : iso![3]!);
  final date = DateTime(year, month, day);
  return date.year == year && date.month == month && date.day == day ? date : null;
}

String formatRecordDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year.toString().padLeft(4, '0')}';

String displayRecordDate(String raw) {
  final date = parseRecordDate(raw);
  return date == null ? raw : formatRecordDate(date);
}

String recordDateForApi(String raw) {
  final date = parseRecordDate(raw);
  if (date == null) return raw; // validation runs before submission
  return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

String testInitial(TestField field,String raw) {
  final v=raw.trim();
  if (field.kind=='number'||field.kind=='positive') return testNumber(v);
  if (field.kind=='date') return displayRecordDate(v);
  return v;
}

class SheetRecordEditor extends StatefulWidget {
  final String book,tab;
  final int? sheetRow;
  final bool canWriteOpenWorkHours;
  final List<String>? original;
  final Map<int,List<String>> options;
  final Color Function(String)? objectColor;
  final Color Function(int,String)? referenceColor;
  final Color Function(String)? employeeColor;
  final SheetCellStyle Function(int)? originalStyle;
  final Future<void> Function(Map<String,String> values,String requestId) onSave;
  const SheetRecordEditor({super.key,required this.book,required this.tab,
    required this.onSave,this.canWriteOpenWorkHours=false,this.sheetRow,this.original,this.options=const {},this.objectColor,this.referenceColor,this.employeeColor,this.originalStyle});
  @override
  State<SheetRecordEditor> createState()=>_SheetRecordEditorState();
}
class _SheetRecordEditorState extends State<SheetRecordEditor> {
  final formKey=GlobalKey<FormState>();
  final controllers=<int,TextEditingController>{};
  late final String requestId;
  bool saving=false;
  String? error;
  List<TestField> get fields=>testFields(widget.book,widget.tab);

  @override
  void initState(){
    super.initState();
    requestId='${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1<<32).toRadixString(16)}';
    for (final f in fields) {
      final r=widget.original;
      final current=r!=null && f.column<r.length ? r[f.column]:'';
      controllers[f.column]=TextEditingController(text:testInitial(f,
        f.kind=='active' && current.isEmpty ? 'Так':current));
    }
  }
  @override
  void dispose(){
    for(final c in controllers.values){c.dispose();}
    super.dispose();
  }

  String? check(TestField f,String? raw){
    final s=(raw??'').trim();
    if(f.required && s.isEmpty)return 'Обов’язкове поле';
    if(s.isEmpty)return null;
    final choices=widget.options[f.column];
    if(choices!=null && !choices.contains(s)) {
      return 'Оберіть значення з довідника';
    }
    if(f.kind=='number'||f.kind=='positive'){
      final n=double.tryParse(testNumber(s));
      if(n==null||!n.isFinite||n<0||(f.kind=='positive'&&n==0))return 'Некоректна сума';
    }
    if(f.kind=='date'){
      final match=RegExp(r'^\d{2}\.\d{2}\.\d{4}$').hasMatch(s);
      final d=parseRecordDate(s);
      if(!match||d==null||d.year<2020||d.year>2100||
        (widget.book=='hours' && d.isBefore(DateTime(2026,8,17))))
        return 'Дата ДД.ММ.РРРР';
    }
    if(f.kind=='time'&&!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(s))
      return 'Час ГГ:ХХ';
    if(f.kind=='active'&&s!='Так'&&s!='Ні')return 'Так або Ні';
    if(f.kind=='operation'&&s!='Надходження'&&s!='Витрати')
      return 'Надходження або Витрати';
    if(s.startsWith('=')||s.startsWith('+')||s.startsWith('@'))
      return 'Формули заборонені';
    return null;
  }

  bool isLockedName(TestField field) =>
      widget.sheetRow != null &&
      field.column == 0 &&
      <String>{'Працівники', 'Обʼєкти', 'Закупівельники', 'Довідники'}
          .contains(widget.tab);

  Future<void> pick(TestField f)async{
    if(f.kind=='date'){
      final first=widget.book=='hours'?DateTime(2026,8,17):DateTime(2020);
      final last=DateTime(2100,12,31);
      var initial=parseRecordDate(controllers[f.column]!.text)??DateTime.now();
      if(initial.isBefore(first)) initial=first;
      if(initial.isAfter(last)) initial=last;
      final chosen=await showDatePicker(context:context,
        initialDate:initial,firstDate:first,lastDate:last,
        initialEntryMode:DatePickerEntryMode.calendarOnly);
      if(chosen!=null&&mounted)controllers[f.column]!.text=formatRecordDate(chosen);
    } else {
      final p=controllers[f.column]!.text.split(':');
      final h=int.tryParse(p.first);
      final m=p.length>1?int.tryParse(p[1]):null;
      final result=await showTimePicker(context:context,
        initialTime:TimeOfDay(hour:h!=null&&h>=0&&h<24?h:8,
          minute:m!=null&&m>=0&&m<60?m:0));
      if(result!=null)controllers[f.column]!.text=
        '${result.hour.toString().padLeft(2,'0')}:${result.minute.toString().padLeft(2,'0')}';
    }
  }

  String errorText(Object exception) {
    final s = exception.toString();
    if (s.contains('EDIT_CONFLICT_REFRESH')) {
      return 'Цей рядок змінено після завантаження. Закрийте форму, оновіть список та повторіть.';
    }
    if (s.contains('LIVE_WRITES_DISABLED') || s.contains('Немає дозволу')) {
      return 'Збереження вимкнене сервером. Перевірте підключення оригіналів.';
    }
    if (s.contains('MISSING_FORMULA_ROW')) {
      return 'Для нового запису не підготовлені розрахункові формули. Дані не змінено.';
    }
    if (s.contains('REQUEST_ID_CONFLICT')) {
      return 'Запит уже використовувався з іншими даними. Закрийте форму, оновіть оригінальну таблицю та перевірте запис.';
    }
    if (s.contains('ADMIN_PIN_REQUIRED')) {
      return 'Сесія адміністратора завершена. Вийдіть і повторно увійдіть із PIN.';
    }
    if (s.contains('DASHBOARD_CAPACITY')) {
      return 'Панель має місце для 7 активних об’єктів. Спочатку розширте розрахунки в таблиці.';
    }
    if (s.contains('SHEET_FULL')) {
      return 'Підготовлений діапазон оригінальної таблиці заповнено. Зверніться до власника.';
    }
    if (s.contains('REQUEST_ALREADY_STARTED')) {
      return 'Попередній запит ще не завершився. Перевірте оригінальну таблицю перед повтором.';
    }
    if (s.contains('WRITE_FAILED_REVIEW')) {
      return 'Помилка часткового запису. Потрібна перевірка журналу дій.';
    }
    if (s.contains('DUPLICATE_NAME') || s.contains('DUPLICATE_RATE_DATE')) {
      return 'Такий запис уже існує в оригінальній таблиці.';
    }
    if (s.contains('EMPLOYEE_NOT_FOUND') || s.contains('PROJECT_NOT_FOUND') ||
        s.contains('BUYER_NOT_FOUND') || s.contains('CATEGORY_NOT_FOUND')) {
      return 'Довідник змінився. Закрийте форму і завантажте його ще раз.';
    }
    return s;
  }

  Future<void> save()async{
    if(saving||!formKey.currentState!.validate())return;
    if (widget.tab=='Робочі години') {
      final end=controllers[4]!.text.trim();
      final pause=double.tryParse(testNumber(controllers[5]!.text))??0;
      if (pause>=24) {
        setState(()=>error='Перерва має бути меншою за 24 години');return;
      }
      if (end.isEmpty && !widget.canWriteOpenWorkHours) {
        setState(()=>error='Для збереження початку без кінця оновіть робочий API.');return;
      }
      if (end.isNotEmpty) {
        final a=controllers[3]!.text.trim().split(':').map(int.parse).toList();
        final b=end.split(':').map(int.parse).toList();
        final duration=(b[0]*60+b[1]-a[0]*60-a[1]+1440)%1440;
        if(duration==0){
          setState(()=>error='Початок і кінець роботи мають відрізнятися');return;
        }
        if(pause*60>=duration){
          setState(()=>error='Перерва має бути меншою за робочий час');return;
        }
      }
      for (final pair in const [(9,10),(11,12)]) {
        final amount=double.tryParse(testNumber(controllers[pair.$1]!.text))??0;
        if(amount>0 && controllers[pair.$2]!.text.trim().isEmpty){
          setState(()=>error='Оберіть місяць авансу або оплати'); return;
        }
      }
    }
    final values=<String,String>{
      for(final f in fields) '${f.column}':
        f.kind=='number'||f.kind=='positive'
          ? testNumber(controllers[f.column]!.text.trim())
          : f.kind=='date' ? recordDateForApi(controllers[f.column]!.text.trim())
          : controllers[f.column]!.text.trim()
    };
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(widget.sheetRow==null?'Додати запис до оригінальної таблиці?':'Редагувати запис в оригінальній таблиці?'),
      content:Text('Вкладка: ${widget.tab}\n'
        '${widget.sheetRow==null?'Новий запис':'Рядок ${widget.sheetRow}'}\n'
        'Збереження змінить оригінальну таблицю та може вплинути на розрахунки.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Скасувати')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Підтвердити')),
      ]));
    if(ok!=true||!mounted)return;
    setState((){saving=true;error=null;});
    try{
      await widget.onSave(values,requestId);
      if(mounted)Navigator.pop(context,true);
    }catch(e){
      if(mounted)setState(()=>error=errorText(e));
    }finally{
      if(mounted)setState(()=>saving=false);
    }
  }

  List<String> fieldChoices(TestField f) {
    if (widget.options.containsKey(f.column)) {
      return [if (!f.required) '', ...widget.options[f.column]!];
    }
    return f.kind == 'active' ? const ['Так','Ні'] : const ['Надходження','Витрати'];
  }

  Color? choiceColor(TestField f,String value) {
    if(value.isEmpty) return null;
    if(f.kind=='active') return value=='Ні'
      ? (widget.tab=='Обʼєкти'?const Color(0xFF9EC4E8):const Color(0xFFE06666))
      : const Color(0xFFFFF8E0);
    if(widget.book=='finance' && widget.tab=='Операції' && const [2,4,6,7].contains(f.column))
      return widget.referenceColor?.call(f.column,value) ??
        (f.kind=='operation' && value=='Надходження' ? const Color(0xFFD9EAD3) :
         f.column==7 ? widget.objectColor?.call(value) : Colors.white);
    if(widget.book=='hours' && widget.tab=='Робочі години') {
      if(f.column==1) return widget.employeeColor?.call(value);
      if(f.column==2) return widget.objectColor?.call(value);
      if(f.column==10 || f.column==12) return widget.objectColor?.call(controllers[2]!.text);
    }
    if(widget.tab=='Історія ставок' && f.column==0) return widget.employeeColor?.call(value);
    return null;
  }
  Color? inputColor(TestField f) {
    if(widget.tab=='Робочі години' && const [2,9,10,11,12].contains(f.column))
      return widget.objectColor?.call(controllers[2]?.text??'');
    if(widget.tab=='Операції') {
      if(f.column==7) return widget.objectColor?.call(controllers[7]?.text??'');
      if(controllers[4]?.text=='Надходження') return widget.referenceColor?.call(4,'Надходження')??const Color(0xFFD9EAD3);
      if(f.column==3) return const Color(0xFFFFF2CC);
      return Colors.white;
    }
    if(widget.tab=='Працівники') return controllers[3]?.text=='Ні'?const Color(0xFFE06666):const Color(0xFFFFF8E0);
    if(widget.tab=='Обʼєкти' && controllers[2]?.text=='Ні') return const Color(0xFF9EC4E8);
    return widget.originalStyle?.call(f.column).background;
  }
  Widget choiceLabel(TestField f, String value) {
    final color=choiceColor(f,value);
    return Row(children: [
      if (color != null) ...[
        Container(width:20,height:20,decoration:BoxDecoration(
          color:color,border:Border.all(color:Colors.black26),borderRadius:BorderRadius.circular(4))),
        const SizedBox(width:8),
      ],
      Expanded(child:Text(value.isEmpty?'Не вибрано':value,overflow:TextOverflow.ellipsis)),
    ]);
  }

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text(widget.sheetRow==null?'Додати запис':'Редагувати запис')),
    body:Form(key:formKey,child:ListView(padding:const EdgeInsets.all(16),children:[
      Text('РОБОЧА • ${widget.tab}',style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
      if(widget.tab=='Робочі години')const Padding(padding:EdgeInsets.only(top:8),
        child:Text('Запишіть початок роботи. Перерву та кінець можна додати пізніше через «Редагувати».')),
      if(widget.tab=='Працівники')const Padding(padding:EdgeInsets.only(top:8),
        child:Text('Ставка розраховується з «Історії ставок» і тут не редагується.')),
      if(widget.tab=='Закупівельники')const Padding(padding:EdgeInsets.only(top:8),
        child:Text('Редагується лише ім’я. Надходження, витрати та баланс — формули.')),
      if(widget.tab=='Довідники')const Padding(padding:EdgeInsets.only(top:8),
        child:Text('Об’єкти надходять із таблиці «Обʼєкти». Тут редагуються лише категорії.')),
      if(widget.sheetRow!=null &&
          <String>{'Працівники', 'Обʼєкти', 'Закупівельники', 'Довідники'}
              .contains(widget.tab))
        const Padding(padding:EdgeInsets.only(top:8),
          child:Text('Назву не можна змінити без міграції залежних записів.')),
      const SizedBox(height:14),
      ...fields.map((f)=>Padding(padding:const EdgeInsets.only(bottom:12),
        child:(f.kind=='active'||f.kind=='operation'||widget.options.containsKey(f.column))
          ? DropdownButtonFormField<String>(
              initialValue:fieldChoices(f).contains(controllers[f.column]!.text)
                  ? controllers[f.column]!.text : null,
              isExpanded:true,
              decoration:InputDecoration(
                labelText:f.name,
                filled:inputColor(f)!=null,fillColor:inputColor(f),
                border:const OutlineInputBorder(),
                helperText:widget.options.containsKey(f.column)
                    ? 'Дані з відповідного довідника Google Sheets' : null,
              ),
              items:fieldChoices(f).map((s)=>DropdownMenuItem(
                value:s,child:choiceLabel(f,s))).toList(),
              onChanged:saving||isLockedName(f)?null:
                (v){setState(()=>controllers[f.column]!.text=v??'');},
              validator:(v)=>check(f,v??controllers[f.column]!.text))
          :TextFormField(
              controller:controllers[f.column],enabled:!saving && !isLockedName(f),
              keyboardType:f.kind=='number'||f.kind=='positive'
                ?const TextInputType.numberWithOptions(decimal:true):TextInputType.text,
              decoration:InputDecoration(labelText:f.name,border:const OutlineInputBorder(),
                filled:inputColor(f)!=null,fillColor:inputColor(f),
                hintText:f.kind=='date'?'ДД.ММ.РРРР':null,
                helperText:f.column==5&&widget.tab=='Робочі години'
                  ?'Перерва в годинах (0,5 = 30 хв)'
                  :f.column==4&&widget.tab=='Робочі години'
                    ?'Залиште порожнім, якщо робота триває':null,
                suffixIcon:f.kind=='date'||f.kind=='time'
                  ?IconButton(icon:Icon(f.kind=='date'?Icons.calendar_month:Icons.schedule),
                    onPressed:()=>pick(f)):null),
              validator:(v)=>check(f,v)))),
      if(error!=null)Padding(padding:const EdgeInsets.only(bottom:12),
        child:SelectableText(error!,style:const TextStyle(color:Colors.red))),
      FilledButton.icon(onPressed:saving?null:save,
        icon:const Icon(Icons.save_outlined),
        label:Text(saving?'Збереження…':widget.sheetRow==null
          ?'Додати в оригінальну таблицю':'Зберегти зміни')),
      if(saving)const LinearProgressIndicator(),
      const SizedBox(height:12),
      const Text('Сервер перевіряє права, змінені рядки та захист формул.',
        style:TextStyle(fontSize:12,color:Color(0xFF51647A))),
    ])));
}
