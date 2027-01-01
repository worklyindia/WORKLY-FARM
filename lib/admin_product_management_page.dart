import 'package:flutter/material.dart';
import 'workly_icon.dart';
import 'workly_spacing.dart';
import 'workly_image.dart';
import 'workly_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'seller_portal.dart';
import 'admin_shared_cost_settings.dart';

class FarmAdminPage extends StatelessWidget {
  const FarmAdminPage({super.key});
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Admin Moderation')),
    body:ListView(padding:const EdgeInsets.all(WorklySpace.x4),children:[
      Card(child:ListTile(
        leading:const Icon(Icons.inventory_2_outlined),
        title:const Text('Product Management'),
        subtitle:const Text('Manage Seller Managed And Workly Mart Managed Products'),
        trailing:const Icon(Icons.chevron_right),
        onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const AdminProductManagementPage())),
      )),
      Card(child:ListTile(
        leading:const Icon(Icons.calculate_outlined),
        title:const Text('Shared Cost Settings'),
        subtitle:const Text('Manage Delivery Cost Allocation'),
        trailing:const Icon(Icons.chevron_right),
        onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const AdminSharedCostSettingsPage())),
      )),
    ]),
  );
}

class AdminProductManagementPage extends StatefulWidget {
  const AdminProductManagementPage({super.key});
  @override State<AdminProductManagementPage> createState()=>_AdminProductManagementPageState();
}

class _AdminProductManagementPageState extends State<AdminProductManagementPage>{
  final db=Supabase.instance.client;
  List<Map<String,dynamic>> rows=[];
  bool loading=true;
  String filter='all';
  String? error;
  final Set<String> updatingModes={};

  Future<void> createProduct() async {
    try {
      final sellers=List<Map<String,dynamic>>.from(await db.from('seller_profiles').select('id,store_name').eq('verification_status','approved').eq('is_suspended',false).order('store_name'));
      if(!mounted)return;
      if(sellers.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No Approved Sellers Available.')));return;}
      String selected=sellers.first['id'].toString();
      final chosen=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
        title:const Text('Select Seller'),
        content:DropdownButtonFormField<String>(value:selected,isExpanded:true,items:[for(final s in sellers)DropdownMenuItem(value:s['id'].toString(),child:Text(s['store_name']?.toString()??'Seller'))],onChanged:(v)=>setDialog(()=>selected=v??selected)),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,selected),child:const Text('Continue'))],
      )));
      if(chosen==null||!mounted)return;
      await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SellerProductEditorPage(adminManaged:true,sellerId:chosen)));
      await load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could Not Start Product Creation: $e')));}
  }

  @override void initState(){super.initState();load();}
  Future<void> load()async{
    setState(()=>loading=true);
    try{
      final user=db.auth.currentUser;
      if(user==null)throw Exception('Admin Sign-In Required.');
      final profile=await db.from('profiles').select('role').eq('id',user.id).maybeSingle();
      if(profile?['role']?.toString()!='admin')throw Exception('Administrator Access Required.');
      final result=await db.from('products').select('id,name,price,discount_percent,status,management_mode,available_quantity,image_paths,seller_id,seller_profiles(store_name)').order('created_at',ascending:false);
      rows=List<Map<String,dynamic>>.from(result);
      error=null;
    }catch(e){error=e.toString();}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> setMode(Map<String,dynamic> row,String mode)async{
    final id=row['id'].toString();
    if(updatingModes.contains(id))return;
    setState(()=>updatingModes.add(id));
    try{
      await db.from('products').update({'management_mode':mode}).eq('id',id);
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Product Management Updated.')));
      await load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Update Failed: $e')));}
    finally{if(mounted)setState(()=>updatingModes.remove(id));}
  }
  @override Widget build(BuildContext context){
    final visible=rows.where((r)=>filter=='all'||r['management_mode']==filter).toList();
    return Scaffold(
      appBar:AppBar(title:const Text('Product Management'),actions:[IconButton(onPressed:createProduct,icon:const Icon(Icons.add_box_outlined),tooltip:'Create Workly Mart Product'),IconButton(onPressed:load,tooltip:'Refresh',icon:const WorklyIcon(Icons.refresh))]),
      body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Padding(padding:const EdgeInsets.all(WorklySpace.x5),child:Text('Could Not Load Products: $error'))):Column(children:[
        Padding(padding:const EdgeInsets.all(WorklySpace.x3),child:DropdownButtonFormField<String>(
          value:filter,decoration:const InputDecoration(labelText:'Management Filter',border:OutlineInputBorder()),
          items:const [DropdownMenuItem(value:'all',child:Text('All Products')),DropdownMenuItem(value:'seller',child:Text('Seller Managed')),DropdownMenuItem(value:'workly_mart',child:Text('Workly Mart Managed'))],
          onChanged:(v)=>setState(()=>filter=v??'all'),
        )),
        Expanded(child:visible.isEmpty?const Center(child:Text('No Products Found.')):ListView.builder(
          padding:const EdgeInsets.fromLTRB(12,0,12,12),itemCount:visible.length,
          itemBuilder:(context,index){
            final row=visible[index];
            final images=row['image_paths'] is List?row['image_paths'] as List:[];
            final mode=row['management_mode']=='workly_mart'?'workly_mart':'seller';
            return Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                if(images.isNotEmpty)SizedBox(width:58,child:WorklyNetworkImage(url:images.first.toString(),aspectRatio:WorklyImageRatio.avatar,semanticLabel:'${row['name']??'Product'} thumbnail',radius:WorklyRadius.control)),
                const SizedBox(width:10),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text(row['name']?.toString()??'Product',style:const TextStyle(fontWeight:FontWeight.w800)),
                  Text('₹${row['price']} • Stock ${row['available_quantity']}'),
                  Text('Seller: ${(row['seller_profiles'] is Map?(row['seller_profiles'] as Map)['store_name']:'Unknown').toString()}'),
                  Text('Status: ${row['status']}'),
                ])),
              ]),
              const SizedBox(height:8),
              DropdownButtonFormField<String>(
                value:mode,decoration:const InputDecoration(labelText:'Product Management',border:OutlineInputBorder(),isDense:true),
                items:const [DropdownMenuItem(value:'seller',child:Text('Seller Managed')),DropdownMenuItem(value:'workly_mart',child:Text('Workly Mart Managed'))],
                onChanged:updatingModes.contains(row['id'].toString())?null:(v){if(v!=null&&v!=mode)setMode(row,v);},
              ),
              Align(alignment:AlignmentDirectional.centerEnd,child:TextButton.icon(
                onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SellerProductEditorPage(product:row,adminManaged:true))).then((_)=>load()),
                icon:const Icon(Icons.edit_outlined),label:const Text('Edit Product'),
              )),
            ])));
          },
        )),
      ]),
    );
  }
}
