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
      final currentUser=Supabase.instance.client.auth.currentUser;
      final uid=currentUser?.id;
      if(uid==null)throw Exception('Sign in to view your customer level.');
      final result=await Supabase.instance.client.rpc('get_customer_trust_stats',params:{'p_customer_id':uid});
      Map<String,dynamic>? protectionResult;
      try { final p=await Supabase.instance.client.rpc('get_customer_protection_status',params:{'p_customer_id':uid}); if(p is Map) protectionResult=Map<String,dynamic>.from(p); } catch (_) { }
      if(mounted)setState(() { stats=result is Map?Map<String,dynamic>.from(result):null; stats?['customer_since']=currentUser?.createdAt; protection=protectionResult; });
    }catch(e){if(mounted)setState(()=>error='Customer Performance Is Temporarily Unavailable.');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  @override void initState(){super.initState();load();}
  @override Widget build(BuildContext context){
    final level=(stats?['current_level']??'New Customer').toString();
    final next=(stats?['next_level']??'Silver Customer').toString();
    final progress=(d('level_progress')/100).clamp(0.0,1.0);
    final customerSince=DateTime.tryParse((stats?['customer_since']??'').toString());
    final metrics=< (String,String,IconData)>[
      ('Total Orders',n('total_orders').toString(),Icons.shopping_bag_outlined),
      ('Delivered Orders',n('delivered_orders').toString(),Icons.task_alt),
      ('Cancelled Orders',n('cancelled_orders').toString(),Icons.cancel_outlined),
      ('Deliveries',n('tracked_deliveries').toString(),Icons.local_shipping_outlined),
      ('On-Time',n('on_time_deliveries').toString(),Icons.local_shipping_outlined),
      ('On-Time Rate',stats?['tracking_data_available']==true?'${d('on_time_delivery_rate').toStringAsFixed(1)}%':'Not Available',Icons.schedule),
      ('Cancellations',n('cancellation_requests').toString(),Icons.event_busy_outlined),
      ('Refunds & Returns',n('refund_return_requests').toString(),Icons.assignment_return_outlined),
    ];
    return Scaffold(appBar:AppBar(title:const Text('Performance'),actions:[IconButton(tooltip:'Customer Level Guide',onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const CustomerLevelGuidePage())),icon:const Icon(Icons.info_outline)),IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(error!),const SizedBox(height:10),OutlinedButton(onPressed:load,child:const Text('Try Again'))])):
      stats==null?const Center(child:Text('Customer Performance Is Not Available.')):ListView(padding:const EdgeInsets.all(16),children:[
        Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(children:[
          Container(padding:const EdgeInsets.all(13),decoration:BoxDecoration(color:const Color(0xFF332B18),shape:BoxShape.circle,border:Border.all(color:const Color(0xFFE0B34D),width:1.5)),child:const Icon(Icons.person_pin_circle_outlined,size:38,color:Color(0xFFE0B34D))),
          const SizedBox(height:8),Container(padding:const EdgeInsets.symmetric(horizontal:22,vertical:12),decoration:BoxDecoration(color:const Color(0xFF4A3B1D),borderRadius:BorderRadius.circular(28),border:Border.all(color:const Color(0xFFE0B34D),width:1.5)),child:Row(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.stars_rounded,color:Color(0xFFFFD77A)),const SizedBox(width:8),Text(level,style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900,color:Colors.white))])),
          const SizedBox(height:8),Text(level=='Diamond Customer'?'Highest Customer Level Achieved':'Progress To $next',style:Theme.of(context).textTheme.bodySmall),
          const SizedBox(height:10),ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:progress,minHeight:10)),
          const SizedBox(height:7),Text('${d('level_progress').toStringAsFixed(1)}% • ${n('delivered_orders')} Delivered Orders',style:const TextStyle(fontWeight:FontWeight.w700)),
        ]))),
        const SizedBox(height:12),
        Builder(builder: (context) {
          final restricted = protection?['cod_restricted'] == true;
          final unavailable = protection == null;
          final color = unavailable ? Colors.blueGrey : restricted ? Colors.red : Colors.green;
          final remaining = protection == null ? 0 : ((protection!['recovery_deliveries_required'] as num? ?? 3).toInt() - (protection!['successful_deliveries_after_last_event'] as num? ?? 0).toInt()).clamp(0, 3);
          final failures = (protection?['verified_failures_90d'] as num? ?? 0).toInt();
          final message = unavailable
              ? 'Account Protection Status Could Not Be Loaded. Refresh To Try Again.'
              : restricted
                  ? 'Reason: $failures Verified Delivery Failures In 90 Days. Fix: Complete $remaining Successful COD Deliveries And Keep Your Address And Phone Reachable.'
                  : 'No Active Restriction. Valid Refunds And Courier Issues Do Not Restrict Your Account.';
          return Card(
            color: color.withValues(alpha: 0.10),
            child: ListTile(
              leading: Icon(unavailable ? Icons.help_outline : restricted ? Icons.gpp_bad_outlined : Icons.verified_user_outlined, color: color, size: 30),
              title: Text(unavailable ? 'Status Unavailable' : restricted ? 'Status: Restricted' : 'Status: Normal', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
              subtitle: Text(message),
            ),
          );
        }),
        const SizedBox(height:14),const Text('Your Order History',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
        const SizedBox(height:8),GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:metrics.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:10,mainAxisSpacing:10,childAspectRatio:1.65),itemBuilder:(c,i){final m=metrics[i];return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.center,children:[Icon(m.$3,color:Theme.of(context).colorScheme.primary),const SizedBox(height:6),Text(m.$2,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),Text(m.$1,maxLines:2,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.bodySmall)])));}),
        const SizedBox(height: 12),
        Card(child: ListTile(
          leading: const Icon(Icons.calendar_month_outlined),
          title: const Text('Customer Since'),
          subtitle: Text(customerSince == null ? 'Not Available' : '${customerSince.day.toString().padLeft(2,'0')}/${customerSince.month.toString().padLeft(2,'0')}/${customerSince.year}'),
        )),
      ]));
  }
  Widget _tier(String title,String rule)=>Card(child:ListTile(leading:const Icon(Icons.workspace_premium_outlined),title:Text(title,style:const TextStyle(fontWeight:FontWeight.w800)),subtitle:Text(rule)));
}


class CustomerLevelGuidePage extends StatelessWidget {
  const CustomerLevelGuidePage({super.key});
  static const Color gold = Color(0xFFE0B34D);
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Customer Level Guide')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
        Text('How Customer Levels Work', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        SizedBox(height: 8), Text('Your level grows with successfully delivered orders. When courier tracking is available, your on-time delivery rate must also meet the level requirement. There is no fixed waiting period; your level is recalculated as order and tracking records update.'),
      ]))),
      const SizedBox(height: 14), const Text('All Customer Levels', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _tier('New Customer', 'Starting level before five qualifying delivered orders.', 'New'),
      _tier('Silver Customer', '5 Delivered Orders • At Least 80% On-Time Delivery Rate When Tracking Data Is Available.', 'Silver'),
      _tier('Gold Customer', '20 Delivered Orders • At Least 85% On-Time Delivery Rate When Tracking Data Is Available.', 'Gold'),
      _tier('Platinum Customer', '50 Delivered Orders • At Least 90% On-Time Delivery Rate When Tracking Data Is Available.', 'Platinum'),
      _tier('Diamond Customer', '100 Delivered Orders • At Least 95% On-Time Delivery Rate When Tracking Data Is Available.', 'Diamond'),
      const SizedBox(height: 14), const Text('What Your Level Does', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _note('Customer Badge', 'Displays your earned customer level as a recognition of successful order and delivery history.'),
      _note('Account History', 'Your delivered orders and courier tracking performance help determine progress to the next level.'),
      const SizedBox(height: 14), const Text('When Can Your Level Drop?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _note('On-Time Delivery Rate', 'If tracking is available and your on-time rate falls below the requirement for your current tier, you may no longer qualify for that level.'),
      _note('Recalculation', 'Levels are recalculated from qualifying delivered orders and available tracking data. A level is not permanently locked once earned.'),
      _note('Order Cancellations And Refunds', 'These are visible in your history, but valid refunds, genuine courier issues and customer support cases do not directly reduce the level under the current level calculation.'),
      const SizedBox(height: 14), const Text('How To Improve Or Recover', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _note('Complete Deliveries', 'Place orders only when you are ready to receive them and keep your delivery details accurate.'),
      _note('Be Reachable', 'Keep your phone switched on and answer the courier when delivery is attempted.'),
      _note('Use Correct Address', 'Provide a complete address and pincode so the courier can find you.'),
      _note('COD Restriction Recovery', 'Three verified COD delivery failures within 90 days can temporarily restrict Cash On Delivery. Complete three successful COD deliveries after the latest verified event to restore COD.'),
      const SizedBox(height: 12),
      const Text('Important: A valid refund or courier-side delay is not treated as a verified customer delivery failure by the protection rules.', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]),
  );
  static Widget _tier(String title, String rule, String rank) => Card(child: ListTile(leading: const Icon(Icons.stars_rounded, color: gold, size: 30), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)), subtitle: Text(rule)));
  static Widget _note(String title, String body) => Card(child: ListTile(leading: const Icon(Icons.verified_user_outlined, color: gold), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(body)));
}
