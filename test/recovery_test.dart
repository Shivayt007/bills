import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../lib/core/constants.dart';
import '../lib/features/admin/domain/backup_codec.dart';
import '../lib/features/admin/domain/recovery.dart';

void main(){
 test('Keep three complete snapshots and reject partial or malformed files',()async{
 final dir=await Directory.systemTemp.createTemp('recovery-test');
 addTearDown(()=>dir.delete(recursive:true));
 final store=RecoveryFiles(dir);
 final data={for(final key in storeKeys.keys)key:<Map<String,dynamic>>[]};
 data['bills']!.add({'bill_no':'demo','payments':[{'amount':99}]});
 List<int> encode()=>utf8.encode(BackupCodec.encode(data,DateTime.utc(2026)));
 for(var i=1;i<=4;i++){await store.save('2026-01-0$i',encode());}
 data.remove('expenses');
 await expectLater(store.save('2026-01-05',encode()),throwsFormatException);
 await expectLater(store.save('2026-01-04',[1]),throwsFormatException);
 final files=await store.list();
 expect(files.length,3);
 expect(files.last.path,endsWith('02.json'));
 expect(BackupCodec.decode(await files.first.readAsBytes())['bills']!.single['payments'][0]['amount'],99);
 });
}
