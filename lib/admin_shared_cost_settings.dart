import 'package:flutter/material.dart';
import 'workly_icon.dart';
import 'workly_spacing.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminSharedCostSettingsPage extends StatefulWidget {
  const AdminSharedCostSettingsPage({super.key});
  @override State<AdminSharedCostSettingsPage> createState()=>_AdminSharedCostSettingsPageState();
}

class _AdminSharedCostSettingsPageState extends State<AdminSharedCostSettingsPage> {
  final db=Supabase.instance.client;
  final customer=TextEditingController(text:'25');
  final seller=TextEditingController(text:'50');
  final platform=TextEditingController(text:'25');
  bool loading=true,saving=false;
  String? error;
  @override void initState(){super.initState();load();}
  @override void dispose(){customer.dispose();seller.dispose();platform.dispose();super.dispose();}

  Future<void> load()async{
    setState(()=>loading=true);
    try{
      final row=await db.from('shared_delivery_cost_settings').select('customer_percent,seller_percent,workly_mart_percent').eq('id',1).single();
      customer.text=(row['customer_percent']??25).toString();
      seller.text=(row['seller_percent']??50).toString();
      platform.text=(row['workly_mart_percent']??25).toString();
      error=null;
    }catch(e){error='Could Not Load Shared Cost Settings: $e';}
    if(mounted)setState(()=>loading=false);
  }

  double? number(TextEditingController c)=>double.tryParse(c.text.trim());
  Future<void> save()async{
    if(saving)return;
    final c=number(customer),s=number(seller),w=number(platform);
    if(c==null||s==null||w==null||[c,s,w].any((v)=>v<0||v>100)){
      setState(()=>error='Enter Valid Percentages Between 0 And 100.');
      return;
    }
    if((c+s+w-100).abs()>0.001){
      setState(()=>error='Total Must Be Exactly 100%. Current Total: ${(c+s+w).toStringAsFixed(2)}%.');
      return;
    }
    setState(()=>saving=true);
    try{
      final user=db.auth.currentUser;
      if(user==null)throw Exception('Admin Sign-In Required.');
      await db.from('shared_delivery_cost_settings').update({
        'customer_percent':c,'seller_percent':s,'workly_mart_percent':w,
        'updated_at':DateTime.now().toUtc().toIso8601String(),'updated_by':user.id,
      }).eq('id',1);
      if(!mounted)return;
      setState(()=>error=null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Shared Cost Settings Updated. New Quotes Will Use These Percentages.')));
    }catch(e){if(mounted)setState(()=>error='Update Failed: $e');}
    if(mounted)setState(()=>saving=false);
  }

  Widget field(String label,TextEditingController controller,String helper){
    return Padding(padding:const EdgeInsets.only(bottom:14),child:TextField(
      controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),
      inputFormatters:[FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      decoration:InputDecoration(labelText:label,suffixText:'%',helperText:helper,border:const OutlineInputBorder()),
      onChanged:(_){if(mounted)setState(()=>error=null);},
    ));
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Shared Cost Settings'),actions:[IconButton(onPressed:loading||saving?null:load,icon:const Icon(Icons.refresh))]),
    body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(WorklySpace.x4),children:[
      Card(child:Padding(padding:const EdgeInsets.all(WorklySpace.x4),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Delivery Cost Split',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),
        const Text('Set how delivery charges are shared. Percentages must total 100%. Changes apply to new quotes and shipments.'),
        const SizedBox(height:18),
        field('Customer Share',customer,'Added To Customer Checkout Total'),
        field('Seller Share',seller,'Deducted From Seller Settlement After Delivery'),
        field('Workly Mart Share',platform,'Platform-Borne Delivery Cost'),
        Builder(builder:(context){
          final total=(number(customer)??0)+(number(seller)??0)+(number(platform)??0);
          return Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
            const Text('Total Allocation',style:TextStyle(fontWeight:FontWeight.w800)),
            Text('${total.toStringAsFixed(2)}%',style:TextStyle(fontWeight:FontWeight.w900,color:(total-100).abs()<0.001?Colors.green:Theme.of(context).colorScheme.error)),
          ]);
        }),
        if(error!=null)...[const SizedBox(height:12),Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))],
        const SizedBox(height:18),
        SizedBox(width:double.infinity,child:FilledButton.icon(
          onPressed:saving?null:save,icon:saving?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.save),
          label:Text(saving?'Saving...':'Save / Update Shared Cost'),
        )),
      ]))),
      const SizedBox(height:8),
      const ListTile(leading:Icon(Icons.info_outline),title:Text('Existing Orders Are Protected'),subtitle:Text('Confirmed order charges stay unchanged. New percentages apply to quotes created after you save.')),
    ]),
  );
}
