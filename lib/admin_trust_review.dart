import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminTrustReviewPage extends StatefulWidget {
  const AdminTrustReviewPage({super.key});
  @override State<AdminTrustReviewPage> createState()=>_AdminTrustReviewPageState();
}

class _AdminTrustReviewPageState extends State<AdminTrustReviewPage> {
  List<Map<String,dynamic>> orders=[];
  String? orderId;
  String subjectType='customer';
  String? sellerId;
  String eventCode='customer_cod_refusal';
  final reason=TextEditingController();
  final evidence=TextEditingController();
  bool loading=true, saving=false;
  String? error;

  List<Map<String,dynamic>> get selectedSellers {
    Map<String,dynamic>? order;
    for(final o in orders){if(o['id'].toString()==orderId){order=o;break;}}
    if(order==null || order['order_items'] is! List) return [];
    final unique=<String,Map<String,dynamic>>{};
    for(final item in order['order_items'] as List) {
      if(item is Map && item['seller_id']!=null) {
        final id=item['seller_id'].toString();
        unique[id]={'id':id,'name':(item['seller_profiles'] is Map ? item['seller_profiles']['store_name'] : null) ?? 'Seller'};
      }
    }
    return unique.values.toList();
  }

  Map<String,dynamic>? get selectedOrder {
    for(final o in orders) { if(o['id'].toString()==orderId) return o; }
    return null;
  }

  List<Map<String,dynamic>> get selectedShipments {
    final value=selectedOrder?['shiprocket_shipments'];
    if(value is List) return value.whereType<Map<String,dynamic>>().toList();
    if(value is Map<String,dynamic>) return [value];
    return [];
  }

  @override void initState(){super.initState();load();}
  @override void dispose(){reason.dispose();evidence.dispose();super.dispose();}

  Future<void> load() async {
    setState(()=>loading=true);
    try {
      final data=await Supabase.instance.client.from('orders')
        .select('id,customer_id,payment_method,status,created_at,order_items(seller_id,seller_profiles(store_name)),shiprocket_shipments(awb_code,current_status,ndr_reason,ndr_payload,ndr_review_status,ndr_last_synced_at,ndr_classification,ndr_buyer_response,ndr_proof_reference,ndr_evidence_source)')
        .order('created_at',ascending:false).limit(100);
      orders=List<Map<String,dynamic>>.from(data);
      orderId=orders.isEmpty?null:orders.first['id'].toString();
      sellerId=selectedSellers.isEmpty?null:selectedSellers.first['id'].toString();
      _resetEvent();
      error=null;
    } catch (_) { error='Could Not Load Recent Orders. Check Admin Access And Try Again.'; }
    if(mounted)setState(()=>loading=false);
  }

  void _resetEvent(){
    eventCode=subjectType=='customer'?'customer_cod_refusal':'seller_wrong_item';
  }

  Future<void> save() async {
    final order=selectedOrder;
    if(order==null || reason.text.trim().length<8 || evidence.text.trim().length<3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Select An Order And Enter A Detailed Reason And Evidence Reference.')));
      return;
    }
    final subjectId=subjectType=='customer' ? order['customer_id']?.toString() : sellerId;
    if(subjectId==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Selected Order Has No Matching Subject.')));return;}
    setState(()=>saving=true);
    try {
      await Supabase.instance.client.rpc('admin_record_marketplace_trust_event',params:{
        'p_subject_type':subjectType,'p_subject_id':subjectId,'p_order_id':order['id'],
        'p_event_code':eventCode,'p_reason':reason.text.trim(),'p_evidence_ref':evidence.text.trim(),
      });
      reason.clear(); evidence.clear();
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Verified Trust Event Saved. Protection Rules Will Recalculate Automatically.')));
    } catch (_) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could Not Save Event. Check Admin Permissions, Order Match, And Duplicate Events.')));
    } finally {if(mounted)setState(()=>saving=false);}
  }

  @override Widget build(BuildContext context){
    final sellers=selectedSellers;
    final ndrs=selectedShipments;
    return Scaffold(
      appBar:AppBar(title:const Text('Trust & Protection Review'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):orders.isEmpty?const Center(child:Text('No Orders Available.')):ListView(padding:const EdgeInsets.all(16),children:[
        const Text('Carrier NDR Evidence',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),
        const Text('Carrier NDR Reasons Are Synced Automatically When An Undelivered Tracking Event Arrives. Review The Carrier Reason And Supporting Data Before Recording Any Customer Fault. An NDR Or RTO Status Alone Never Creates A Penalty.'),
        const SizedBox(height:12),
        if(ndrs.isEmpty) const Text('No Carrier Shipment Or NDR Data Is Available For This Order.'),
        ...ndrs.map((s){
          final payload=s['ndr_payload'] is Map ? Map<String,dynamic>.from(s['ndr_payload']) : <String,dynamic>{};
          final history=payload['history'] is List ? (payload['history'] as List) : const [];
          final latest=history.isNotEmpty && history.last is Map ? Map<String,dynamic>.from(history.last as Map) : <String,dynamic>{};
          final response=(s['ndr_buyer_response']??latest['sms_response']??latest['customer_response'])?.toString();
          final proof=(s['ndr_proof_reference']??latest['proof_recording']??latest['proof_image']??'').toString();
          return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('AWB: ${s['awb_code']??'Not Available'}',style:const TextStyle(fontWeight:FontWeight.bold)),
            Text('Shipment Status: ${s['current_status']??'Unknown'}'),
            Text('NDR Reason: ${s['ndr_reason']??'Reason Not Returned By Carrier'}'),
            Text('Automated Triage: ${(s['ndr_classification']??'unknown').toString().replaceAll('_',' ').toUpperCase()}'),
            Text('Buyer Response: ${response??'Not Provided'}'),
            Text('Proof Reference: ${proof.isEmpty?'Not Provided':proof}'),
            Text('Proof Reference: ${proof.isEmpty?'Not Provided':proof}'),
            Text('Evidence Source: ${s['ndr_evidence_source']??'Not Available'}'),
            Text('Last Synced: ${s['ndr_last_synced_at']??'Not Available'}'),
            Text('Review Status: ${s['ndr_review_status']??'Not Synced'}'),
          ])));
        }),
        const Divider(height:28),
        const Text('Record A Verified Event',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),
        const Text('Only Record Confirmed Customer-Side COD Failures Or Confirmed Seller Fault. Valid Refunds, Returns, Courier Delays, And Courier Failures Must Not Be Recorded.'),
        const SizedBox(height:16),
        DropdownButtonFormField<String>(value:orderId,decoration:const InputDecoration(labelText:'Order',border:OutlineInputBorder()),items:orders.map((o){
          final id=o['id'].toString();
          return DropdownMenuItem(value:id,child:Text('${id.substring(0,8)} • ${(o['payment_method']??'').toString().toUpperCase()} • ${o['status']}',overflow:TextOverflow.ellipsis));
        }).toList(),onChanged:(v)=>setState(() { orderId=v; sellerId=selectedSellers.isEmpty?null:selectedSellers.first['id'].toString(); })),
        const SizedBox(height:12),
        DropdownButtonFormField<String>(value:subjectType,decoration:const InputDecoration(labelText:'Account Type',border:OutlineInputBorder()),items:const [
          DropdownMenuItem(value:'customer',child:Text('Customer')),
          DropdownMenuItem(value:'seller',child:Text('Seller')),
        ],onChanged:(v)=>setState(() { subjectType=v??'customer'; _resetEvent(); })),
        const SizedBox(height:12),
        if(subjectType=='seller')
          DropdownButtonFormField<String>(value:sellerId,decoration:const InputDecoration(labelText:'Seller',border:OutlineInputBorder()),items:sellers.map((s)=>DropdownMenuItem(value:s['id'].toString(),child:Text(s['name'].toString(),overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>setState(()=>sellerId=v)),
        DropdownButtonFormField<String>(value:eventCode,decoration:const InputDecoration(labelText:'Verified Event',border:OutlineInputBorder()),items:(subjectType=='customer'?const [
          DropdownMenuItem(value:'customer_cod_refusal',child:Text('Customer Refused COD Delivery')),
          DropdownMenuItem(value:'customer_unavailable',child:Text('Customer Unavailable For COD Delivery')),
        ]:const [
          DropdownMenuItem(value:'seller_wrong_item',child:Text('Seller Sent Wrong Item')),
          DropdownMenuItem(value:'seller_quality_failure',child:Text('Verified Seller Product Quality Failure')),
          DropdownMenuItem(value:'seller_no_dispatch',child:Text('Seller Failed To Dispatch')),
        ]).toList(),onChanged:(v)=>setState(()=>eventCode=v??eventCode)),
        const SizedBox(height:12),
        TextField(controller:reason,minLines:2,maxLines:4,decoration:const InputDecoration(labelText:'Reason And Verification Notes',hintText:'Describe the confirmed event and why it is attributable to this account.',border:OutlineInputBorder())),
        const SizedBox(height:12),
        TextField(controller:evidence,decoration:const InputDecoration(labelText:'Evidence Reference',hintText:'Carrier NDR / Proof / Support Case Reference',border:OutlineInputBorder())),
        const SizedBox(height:16),
        FilledButton.icon(onPressed:saving?null:save,icon:saving?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.verified_user_outlined),label:Text(saving?'Saving...':'Save Verified Event')),
        const SizedBox(height:12),
        const Text('Automatic Rules',style:TextStyle(fontWeight:FontWeight.w900)),
        const Text('Customer: 3 Verified COD Failures Within 90 Days Temporarily Disable COD. 3 Successful COD Deliveries Restore It.\nSeller: 3 Verified Seller-Fault Events Within 90 Days Temporarily Pause New Order Intake. 5 Successful Deliveries Restore It.'),
      ]),
    );
  }
}
