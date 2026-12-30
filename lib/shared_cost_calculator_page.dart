import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SharedCostCalculatorPage extends StatefulWidget {
  const SharedCostCalculatorPage({super.key});
  @override State<SharedCostCalculatorPage> createState()=>_SharedCostCalculatorPageState();
}
class _SharedCostCalculatorPageState extends State<SharedCostCalculatorPage> {
  final product=TextEditingController(text:'1000');
  final delivery=TextEditingController(text:'200');
  final reverse=TextEditingController(text:'150');
  bool loading=true; double customer=25,seller=50,workly=25; String? error;
  @override void initState(){super.initState();_load();}
  @override void dispose(){product.dispose();delivery.dispose();reverse.dispose();super.dispose();}
  Future<void> _load()async{
    try{final rows=await Supabase.instance.client.rpc('get_shared_cost_split');
      if(rows is List && rows.isNotEmpty){final row=Map<String,dynamic>.from(rows.first as Map);
        customer=(row['customer_percent'] as num).toDouble();seller=(row['seller_percent'] as num).toDouble();workly=(row['workly_mart_percent'] as num).toDouble();
      }else{error='Shared Cost Settings Are Not Available Right Now.';}
    }catch(_){error='Could Not Load The Latest Shared Cost Settings.';}
    if(mounted)setState(()=>loading=false);
  }
  double amount(TextEditingController c)=>double.tryParse(c.text.trim())??0;
  String money(double v)=>'₹${v.toStringAsFixed(2)}';
  Widget amountField(String label,TextEditingController c)=>TextField(controller:c,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:label,prefixText:'₹ ',border:const OutlineInputBorder()),onChanged:(_)=>setState((){}));
  Widget shareCard(String label,double percent,double value,IconData icon)=>Card(child:ListTile(leading:Icon(icon),title:Text(label,style:const TextStyle(fontWeight:FontWeight.w800)),subtitle:Text('${percent.toStringAsFixed(2)}% Share'),trailing:Text(money(value),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16))));
  @override Widget build(BuildContext context){
    final p=amount(product),d=amount(delivery),r=amount(reverse);
    final cf=d*customer/100,sf=d*seller/100,wf=d*workly/100;
    final cr=r*customer/100,sr=r*seller/100,wr=r*workly/100;
    return Scaffold(appBar:AppBar(title:const Text('Shared Cost Calculator'),actions:[IconButton(onPressed:loading?null:_load,icon:const Icon(Icons.refresh))]),
      body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
        const Text('Understand Delivery Cost Sharing',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),const Text('This calculator uses the latest percentages saved by Workly Mart Admin. Change the amounts below to see how the cost is divided.'),
        if(error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
        const SizedBox(height:16),
        Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Current Admin Split',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),const SizedBox(height:10),
          Text('Customer ${customer.toStringAsFixed(2)}%  •  Seller ${seller.toStringAsFixed(2)}%  •  Workly Mart ${workly.toStringAsFixed(2)}%',style:const TextStyle(fontWeight:FontWeight.w700)),
          const SizedBox(height:8),ClipRRect(borderRadius:BorderRadius.circular(20),child:Row(children:[
            Expanded(flex:customer.round().clamp(1,100),child:Container(height:12,color:Colors.blue)),
            Expanded(flex:seller.round().clamp(1,100),child:Container(height:12,color:Colors.orange)),
            Expanded(flex:workly.round().clamp(1,100),child:Container(height:12,color:Colors.green)),
          ])),
        ]))),
        const SizedBox(height:12),const Text('Example 1: Normal Delivery',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),const SizedBox(height:8),
        amountField('Product Price',product),const SizedBox(height:10),amountField('Delivery Charge',delivery),const SizedBox(height:10),
        Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Customer Delivery Share: ${money(cf)}'),Text('Seller Delivery Share: ${money(sf)}'),Text('Workly Mart Delivery Share: ${money(wf)}'),const Divider(),
          Text('Customer Checkout Example: ${money(p+cf)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),
          const SizedBox(height:4),const Text('Product Price + Customer Share. Actual checkout totals can also include other applicable charges or discounts.'),
        ]))),
        const SizedBox(height:18),const Text('Example 2: Product Refund / Reverse Delivery',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),const SizedBox(height:6),
        const Text('Enter the actual verified reverse delivery charge. The same saved Shared Cost percentages are applied for customer fault and seller fault.'),
        const SizedBox(height:10),amountField('Actual Reverse Delivery Charge',reverse),const SizedBox(height:10),
        shareCard('Customer Reverse Delivery Share',customer,cr,Icons.person_outline),
        shareCard('Seller Reverse Delivery Share',seller,sr,Icons.storefront_outlined),
        shareCard('Workly Mart Reverse Delivery Share',workly,wr,Icons.business_outlined),
        Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Illustrative Customer Product Refund',style:TextStyle(fontWeight:FontWeight.w900)),const SizedBox(height:6),
          Text('${money(p)} Product Amount − ${money(cr)} Customer Reverse Share'),const SizedBox(height:6),
          Text(money((p-cr).clamp(0,double.infinity)),style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900)),
          const SizedBox(height:4),const Text('Before any original delivery-fee refund or other policy adjustment. Seller product-sale reversal and seller reverse-delivery share are accounted for separately in the seller wallet.'),
        ]))),
        const SizedBox(height:12),const ListTile(leading:Icon(Icons.info_outline),title:Text('Important'),subtitle:Text('This is an explanatory estimate, not a payment or refund action. Actual settlement uses the order’s saved checkout breakdown and verified courier charges. Existing orders keep their saved terms; admin updates apply to new quotes/orders.')),
      ]));
  }
}