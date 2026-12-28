import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CustomerTrustPage extends StatefulWidget {
  const CustomerTrustPage({super.key});
  @override State<CustomerTrustPage> createState()=>_CustomerTrustPageState();
}
class _CustomerTrustPageState extends State<CustomerTrustPage>{
  Map<String,dynamic>? stats; Map<String,dynamic>? protection; bool loading=true; String? error;
  int n(String k)=>(stats?[k] as num?)?.toInt()??0;
  double d(String k)=>(stats?[k] as num?)?.toDouble()??0;
  Future<void> load()async{
    setState(()=>loading=true); error=null;
    try{
      final uid=Supabase.instance.client.auth.currentUser?.id;
      if(uid==null)throw Exception('Sign in to view your customer level.');
      final result=await Supabase.instance.client.rpc('get_customer_trust_stats',params:{'p_customer_id':uid});
      Map<String,dynamic>? protectionResult;
      try { final p=await Supabase.instance.client.rpc('get_customer_protection_status',params:{'p_customer_id':uid}); if(p is Map) protectionResult=Map<String,dynamic>.from(p); } catch (_) { }
      if(mounted)setState(() { stats=result is Map?Map<String,dynamic>.from(result):null; protection=protectionResult; });
    }catch(e){if(mounted)setState(()=>error='Customer Performance Is Temporarily Unavailable.');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  @override void initState(){super.initState();load();}
  @override Widget build(BuildContext context){
    final level=(stats?['current_level']??'New Customer').toString();
    final next=(stats?['next_level']??'Silver Customer').toString();
    final progress=(d('level_progress')/100).clamp(0.0,1.0);
    final metrics=< (String,String,IconData)>[
      ('Total Orders',n('total_orders').toString(),Icons.shopping_bag_outlined),
      ('Delivered Orders',n('delivered_orders').toString(),Icons.task_alt),
      ('Cancelled Orders',n('cancelled_orders').toString(),Icons.cancel_outlined),
      ('Tracked Deliveries',n('tracked_deliveries').toString(),Icons.local_shipping_outlined),
      ('On-Time Deliveries',n('on_time_deliveries').toString(),Icons.local_shipping_outlined),
      ('On-Time Rate',stats?['tracking_data_available']==true?'${d('on_time_delivery_rate').toStringAsFixed(1)}%':'Not Available',Icons.schedule),
      ('Cancellation Requests',n('cancellation_requests').toString(),Icons.event_busy_outlined),
      ('Refund / Return Requests',n('refund_return_requests').toString(),Icons.assignment_return_outlined),
      ('Order Completion','${d('order_completion_rate').toStringAsFixed(1)}%',Icons.verified_outlined),
    ];
    return Scaffold(appBar:AppBar(title:const Text('Customer Trust & Level'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(error!),const SizedBox(height:10),OutlinedButton(onPressed:load,child:const Text('Try Again'))])):
      stats==null?const Center(child:Text('Customer Performance Is Not Available.')):ListView(padding:const EdgeInsets.all(16),children:[
        Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
          const Icon(Icons.workspace_premium,size:42,color:Color(0xFFB58A36)),
          const SizedBox(height:8),Text(level,style:const TextStyle(fontSize:24,fontWeight:FontWeight.w900)),
          const SizedBox(height:8),Text(level=='Diamond Customer'?'Highest Customer Level Achieved':'Progress To $next',style:Theme.of(context).textTheme.bodySmall),
          const SizedBox(height:10),ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:progress,minHeight:10)),
          const SizedBox(height:7),Text('${d('level_progress').toStringAsFixed(1)}% • ${n('delivered_orders')} Delivered Orders',style:const TextStyle(fontWeight:FontWeight.w700)),
        ]))),
        const SizedBox(height:12),
        Card(child:ListTile(leading:Icon(protection?['cod_restricted']==true?Icons.lock_outline:Icons.verified_user_outlined,color:protection?['cod_restricted']==true?Colors.orange:Colors.green),title:Text(protection?['cod_restricted']==true?'Cash On Delivery Temporarily Limited':'Account Protection Active',style:const TextStyle(fontWeight:FontWeight.w800)),subtitle:Text(protection==null?'Protection Status Could Not Be Loaded.':protection!['cod_restricted']==true?'${(protection!['verified_failures_90d'] as num? ?? 0).toInt()} Verified Delivery Failures In 90 Days. Complete ${((protection!['recovery_deliveries_required'] as num? ?? 3).toInt()-(protection!['successful_deliveries_after_last_event'] as num? ?? 0).toInt()).clamp(0,3)} Successful COD Deliveries To Restore COD.':'No Active COD Restriction. Valid Refunds And Courier Issues Do Not Trigger Restrictions.'))),
        const SizedBox(height:14),const Text('Your Order History',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
        const SizedBox(height:8),GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:metrics.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:1.65),itemBuilder:(c,i){final m=metrics[i];return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.center,children:[Icon(m.$3,color:Theme.of(context).colorScheme.primary),const SizedBox(height:6),Text(m.$2,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),Text(m.$1,style:Theme.of(context).textTheme.bodySmall)])));}),
        const SizedBox(height:14),const Text('Customer Levels',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
        _tier('Silver Customer','5 Delivered Orders • 80% On-Time Delivery'),
        _tier('Gold Customer','20 Delivered Orders • 85% On-Time Delivery'),
        _tier('Platinum Customer','50 Delivered Orders • 90% On-Time Delivery'),
        _tier('Diamond Customer','100 Delivered Orders • 95% On-Time Delivery'),
        const SizedBox(height:12),const Text('Fair Account Protection',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
        const Text('Refunds and returns are customer rights. A valid refund, seller issue, damaged item, or courier delay does not automatically reduce your level. Cancellation and refund counts are shown transparently; repeated confirmed delivery failures may be reviewed before Cash On Delivery is limited.'),
        const SizedBox(height:8),Text(stats?['tracking_data_available']==true?'On-Time Rate Uses Only Deliveries With Verified Carrier ETA And Delivered Time.':'Carrier Timing Data Is Not Available Yet. Missing Tracking Data Does Not Reduce Your Customer Level.',style:const TextStyle(fontSize:12,color:Colors.grey)),
      ]));
  }
  Widget _tier(String title,String rule)=>Card(child:ListTile(leading:const Icon(Icons.workspace_premium_outlined),title:Text(title,style:const TextStyle(fontWeight:FontWeight.w800)),subtitle:Text(rule)));
}
