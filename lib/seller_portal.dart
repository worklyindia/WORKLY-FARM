import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'revos_seller_tools.dart';

class SellerPortalPage extends StatefulWidget {
  const SellerPortalPage({super.key});
  @override State<SellerPortalPage> createState()=>_SellerPortalPageState();
}

class _SellerPortalPageState extends State<SellerPortalPage> {
  final db=Supabase.instance.client;
  Map<String,dynamic>? seller;
  List<Map<String,dynamic>> products=[],orders=[];
  bool loading=true;
  String? failure;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState(()=>loading=true);
    try{
      final user=db.auth.currentUser;
      if(user==null){setState(()=>loading=false);return;}
      final s=await db.from('seller_profiles').select().eq('user_id',user.id).maybeSingle();
      var p=<Map<String,dynamic>>[],o=<Map<String,dynamic>>[];
      if(s!=null && s['verification_status']=='approved' && s['is_suspended']!=true){
        p=List<Map<String,dynamic>>.from(await db.from('products').select('id,name,description,price,unit,available_quantity,status,image_paths,created_at,category_id,state,district').eq('seller_id',s['id']).order('created_at',ascending:false));
        o=List<Map<String,dynamic>>.from(await db.from('seller_order_fulfillments').select('id,order_id,status,updated_at,orders(id,created_at,delivery_address,order_items(quantity,unit_price,products(name)))').eq('seller_id',s['id']).order('updated_at',ascending:false));
      }
      if(mounted)setState(() { seller=s; products=p; orders=o; loading=false; failure=null; });
    }catch(e){if(mounted)setState(() { loading=false; failure=e.toString(); });}
  }
  Future<void> apply() async {
    final store=TextEditingController(),owner=TextEditingController(),state=TextEditingController(),district=TextEditingController(),address=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Seller application'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        for(final entry in [('Store name',store),('Owner name',owner),('State',state),('District',district),('Full address',address)])
          Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:entry.$2,decoration:InputDecoration(labelText:entry.$1,border:const OutlineInputBorder()))),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit'))],
    ));
    if(ok!=true)return;
    if(store.text.trim().isEmpty||owner.text.trim().isEmpty){_note('Store name and owner name are required.');return;}
    try{
      final existing=seller;
      final values={'store_name':store.text.trim(),'owner_name':owner.text.trim(),'state':state.text.trim(),'district':district.text.trim(),'address':address.text.trim(),'verification_status':'pending','is_suspended':false,'suspended_at':null,'reapply_after':null};
      if(existing==null){await db.from('seller_profiles').insert({...values,'user_id':db.auth.currentUser!.id});}
      else{await db.from('seller_profiles').update(values).eq('id',existing['id']);}
      _note('Seller application submitted.');await load();
    }catch(e){_note('Application failed: $e');}
  }
  void _note(String value)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  Future<void> open(Widget page)=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>page)).then((_)=>load());
  @override Widget build(BuildContext context){
    if(db.auth.currentUser==null)return Scaffold(appBar:AppBar(title:const Text('Seller Centre')),body:const Center(child:Text('Sign in to continue.')));
    if(loading)return Scaffold(appBar:AppBar(title:const Text('Seller Dashboard')),body:const Center(child:CircularProgressIndicator()));
    if(failure!=null)return Scaffold(appBar:AppBar(title:const Text('Seller Dashboard')),body:Center(child:Text('Could not load seller data: $failure')));
    if(seller==null)return Scaffold(appBar:AppBar(title:const Text('Become a seller')),body:Center(child:FilledButton.icon(onPressed:apply,icon:const Icon(Icons.storefront),label:const Text('Create seller application'))));
    if(seller!['verification_status']!='approved' || seller!['is_suspended']==true){
      final until=seller!['reapply_after']==null?null:DateTime.tryParse(seller!['reapply_after'].toString());
      final locked=seller!['is_suspended']==true && until!=null && until.isAfter(DateTime.now());
      return Scaffold(appBar:AppBar(title:const Text('Seller application')),body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
        Icon(locked?Icons.lock_clock:Icons.hourglass_top,size:52),
        const SizedBox(height:12),
        Text(locked?'Seller access removed':'Application ${seller!['verification_status']}',style:const TextStyle(fontWeight:FontWeight.w900)),
        Text(seller!['store_name'].toString()),
        if(locked)Text('You can apply again after ${until.toLocal().toString().split('.').first}'),
        if(!locked)FilledButton(onPressed:apply,child:const Text('Apply again')),
        OutlinedButton(onPressed:load,child:const Text('Refresh status')),
      ]))));
    }
    final active=products.where((p)=>p['status']=='active').length;
    final pending=products.where((p)=>p['status']=='pending_review').length;
    return Scaffold(appBar:AppBar(title:const Text('Seller Dashboard'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
      body:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
                GridView.count(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),crossAxisCount:2,childAspectRatio:1.75,mainAxisSpacing:10,crossAxisSpacing:10,children:[
          _metric('Products',products.length,Icons.inventory_2_outlined),
          _metric('Active',active,Icons.check_circle_outline),
          _metric('Pending review',pending,Icons.hourglass_top),
          _metric('Orders',orders.length,Icons.receipt_long_outlined),
        ]),
        const SizedBox(height:18),
        _tile(Icons.add_box_outlined,'Add new product','Create a new listing',()=>open(const SellerProductEditorPage())),
        _tile(Icons.inventory_2_outlined,'My products','View, edit and remove each listing',()=>open(SellerProductsPage(products:products))),
        _tile(Icons.receipt_long_outlined,'Orders & fulfilment','Review orders and update processing status',()=>open(SellerOrdersPage(orders:orders))),
        _tile(Icons.insights_outlined,'Seller Growth','Sales performance by date range',()=>open(const RevosSellerToolsPage())),
        _tile(Icons.store_mall_directory_outlined,'Store settings','Business details, address and location',()=>open(SellerStoreSettingsPage(seller:seller!))),
      ])));
  }
  Widget _metric(String label,int value,IconData icon)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[Icon(icon,color:Theme.of(context).colorScheme.primary),const SizedBox(width:9),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.center,children:[Text('$value',style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900)),Text(label,style:Theme.of(context).textTheme.bodySmall)]))])));
  Widget _tile(IconData icon,String title,String subtitle,VoidCallback onTap)=>Card(margin:const EdgeInsets.only(bottom:9),child:ListTile(leading:Icon(icon,color:Theme.of(context).colorScheme.primary),title:Text(title,style:const TextStyle(fontWeight:FontWeight.w800)),subtitle:Text(subtitle),trailing:const Icon(Icons.chevron_right),onTap:onTap));
}

class SellerProductsPage extends StatelessWidget {
  const SellerProductsPage({super.key,required this.products});
  final List<Map<String,dynamic>> products;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('My products'),actions:[IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SellerProductEditorPage())),icon:const Icon(Icons.add))]),body:products.isEmpty?const Center(child:Text('No products listed yet.')):ListView.builder(padding:const EdgeInsets.all(12),itemCount:products.length,itemBuilder:(context,index){final p=products[index];final images=p['image_paths'] is List?p['image_paths'] as List:[];return Card(child:ListTile(leading:images.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.network(images.first.toString(),width:58,height:58,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.image_not_supported))):const CircleAvatar(child:Icon(Icons.inventory_2)),title:Text(p['name'].toString()),subtitle:Text('₹${p['price']} / ${p['unit']} • Stock ${p['available_quantity']}\n${p['status']}'),isThreeLine:true,trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SellerProductDetailPage(product:p)))));}));
}

class SellerProductDetailPage extends StatelessWidget {
  const SellerProductDetailPage({super.key,required this.product});
  final Map<String,dynamic> product;
  @override Widget build(BuildContext context){final images=product['image_paths'] is List?product['image_paths'] as List:[];return Scaffold(appBar:AppBar(title:const Text('Product details'),actions:[IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SellerProductEditorPage(product:product))),icon:const Icon(Icons.edit_outlined))]),body:ListView(padding:const EdgeInsets.all(16),children:[
    if(images.isNotEmpty)ClipRRect(borderRadius:BorderRadius.circular(16),child:Image.network(images.first.toString(),height:220,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const SizedBox(height:180,child:Icon(Icons.image_not_supported)))),
    const SizedBox(height:14),Text(product['name'].toString(),style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w900)),
    Text('₹${product['price']} / ${product['unit']}',style:Theme.of(context).textTheme.titleLarge?.copyWith(color:Theme.of(context).colorScheme.primary)),
    ListTile(title:const Text('Available stock'),subtitle:Text('${product['available_quantity']} ${product['unit']}')),
    ListTile(title:const Text('Listing status'),subtitle:Text(product['status'].toString().replaceAll('_',' '))),
    ListTile(title:const Text('Location'),subtitle:Text('${product['district']??'Not set'}, ${product['state']??'Not set'}')),
    ListTile(title:const Text('Description'),subtitle:Text((product['description']??'No description').toString())),
    FilledButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SellerProductEditorPage(product:product))),icon:const Icon(Icons.edit),label:const Text('Edit product')),
    OutlinedButton.icon(onPressed:()async{final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Remove product?'),content:const Text('This listing will be deleted if it has no order history.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))]));if(ok!=true)return;try{await Supabase.instance.client.from('products').delete().eq('id',product['id']);if(context.mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Product deleted')));Navigator.pop(context);}}catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Delete failed: $e')));}},icon:const Icon(Icons.delete_outline),label:const Text('Delete product')),
  ]));}
}

class SellerProductEditorPage extends StatefulWidget {
  const SellerProductEditorPage({super.key,this.product});
  final Map<String,dynamic>? product;
  @override State<SellerProductEditorPage> createState()=>_SellerProductEditorPageState();
}
class _SellerProductEditorPageState extends State<SellerProductEditorPage>{
  final db=Supabase.instance.client;
  late final name=TextEditingController(text:widget.product?['name']?.toString()??''),description=TextEditingController(text:widget.product?['description']?.toString()??''),price=TextEditingController(text:widget.product?['price']?.toString()??''),stock=TextEditingController(text:widget.product?['available_quantity']?.toString()??'');
  List<Map<String,dynamic>> categories=[];String? categoryId;String unit='kg';XFile? image;bool loading=true,saving=false;
  @override void initState(){super.initState();categoryId=widget.product?['category_id']?.toString();unit=widget.product?['unit']?.toString()??'kg';load();}
  @override void dispose(){name.dispose();description.dispose();price.dispose();stock.dispose();super.dispose();}
  Future<void> load()async{try{final c=await db.from('categories').select('id,name').eq('is_active',true).order('sort_order');if(mounted)setState(() { categories=List<Map<String,dynamic>>.from(c); loading=false; });}catch(e){if(mounted)setState(()=>loading=false);}}
  Future<void> pick()async{final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:82,maxWidth:1800);if(f!=null&&mounted)setState(()=>image=f);}
  Future<void> save()async{final p=num.tryParse(price.text.trim()),q=num.tryParse(stock.text.trim());if(name.text.trim().isEmpty||p==null||p<=0||q==null||q<0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Enter valid name, price and stock.')));return;}setState(()=>saving=true);try{
    final user=db.auth.currentUser!;final seller=await db.from('seller_profiles').select('id,state,district').eq('user_id',user.id).single();final images=List<String>.from(widget.product?['image_paths']??[]);
    if(image!=null){final path='${user.id}/${DateTime.now().microsecondsSinceEpoch}.jpg';await db.storage.from('product-images').upload(path,File(image!.path),fileOptions:const FileOptions(contentType:'image/jpeg'));images.add(db.storage.from('product-images').getPublicUrl(path));}
    final values={'name':name.text.trim(),'description':description.text.trim(),'category_id':categoryId,'price':p,'unit':unit,'available_quantity':q,'state':seller['state'],'district':seller['district'],'image_paths':images};
    if(widget.product==null){await db.from('products').insert({...values,'seller_id':seller['id'],'status':'pending_review'});}else{await db.from('products').update({...values,'status':'pending_review'}).eq('id',widget.product!['id']);}
    if(mounted){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(widget.product==null?'Product submitted for approval':'Product updated and sent for review')));Navigator.pop(context);}
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Save failed: $e')));}finally{if(mounted)setState(()=>saving=false);}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.product==null?'New product':'Edit product')),body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
    TextField(controller:name,decoration:const InputDecoration(labelText:'Product name',border:OutlineInputBorder())),
    const SizedBox(height:12),TextField(controller:description,maxLines:4,decoration:const InputDecoration(labelText:'Description',border:OutlineInputBorder())),
    const SizedBox(height:12),DropdownButtonFormField<String>(value:categoryId,decoration:const InputDecoration(labelText:'Category',border:OutlineInputBorder()),items:categories.map((c)=>DropdownMenuItem(value:c['id'].toString(),child:Text(c['name'].toString()))).toList(),onChanged:(v)=>setState(()=>categoryId=v)),
    const SizedBox(height:12),OutlinedButton.icon(onPressed:pick,icon:const Icon(Icons.photo_library_outlined),label:Text(image==null?'Add product photo':'Change product photo')),
    if(image!=null)Image.file(File(image!.path),height:160,fit:BoxFit.cover),
    const SizedBox(height:12),TextField(controller:price,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Price (₹)',border:OutlineInputBorder())),
    const SizedBox(height:12),Row(children:[Expanded(child:TextField(controller:stock,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Stock quantity',border:OutlineInputBorder()))),const SizedBox(width:10),Expanded(child:DropdownButtonFormField<String>(value:unit,decoration:const InputDecoration(labelText:'Unit'),items:['kg','quintal','tonne','piece','bag','litre'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>unit=v??'kg')))]),
    const SizedBox(height:12),FilledButton.icon(onPressed:saving?null:save,icon:const Icon(Icons.save_outlined),label:Text(saving?'Saving...':'Save product')),
  ]));
}

class SellerStoreSettingsPage extends StatefulWidget {
  const SellerStoreSettingsPage({super.key,required this.seller});
  final Map<String,dynamic> seller;
  @override State<SellerStoreSettingsPage> createState()=>_SellerStoreSettingsPageState();
}
class _SellerStoreSettingsPageState extends State<SellerStoreSettingsPage>{
  final db=Supabase.instance.client;
  late final store=TextEditingController(text:widget.seller['store_name']?.toString()??''),owner=TextEditingController(text:widget.seller['owner_name']?.toString()??''),state=TextEditingController(text:widget.seller['state']?.toString()??''),district=TextEditingController(text:widget.seller['district']?.toString()??''),address=TextEditingController(text:widget.seller['address']?.toString()??'');
  XFile? logo; bool saving=false,uploading=false;
  @override void dispose(){store.dispose();owner.dispose();state.dispose();district.dispose();address.dispose();super.dispose();}
  Future<void> pickLogo()async{final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:86,maxWidth:1200);if(f!=null&&mounted)setState(()=>logo=f);}
  Future<String?> uploadLogo()async{if(logo==null)return widget.seller['logo_url']?.toString();final user=db.auth.currentUser!;final path='${user.id}/seller-logo-${DateTime.now().microsecondsSinceEpoch}.jpg';await db.storage.from('product-images').upload(path,File(logo!.path),fileOptions:const FileOptions(contentType:'image/jpeg'));return db.storage.from('product-images').getPublicUrl(path);}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Store settings')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Store logo',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    Center(child:Column(children:[
      CircleAvatar(radius:48,backgroundImage:logo!=null?FileImage(File(logo!.path)):((widget.seller['logo_url']?.toString().isNotEmpty??false)?NetworkImage(widget.seller['logo_url'].toString()) as ImageProvider: null),child:logo==null&&(widget.seller['logo_url']==null)?const Icon(Icons.storefront,size:38):null),
      const SizedBox(height:8),OutlinedButton.icon(onPressed:pickLogo,icon:const Icon(Icons.upload_outlined),label:Text(logo==null?'Upload store logo':'Change store logo')),
    ])),
    const SizedBox(height:18),const Text('Business profile',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    for(final e in [('Store name',store),('Owner name',owner),('State',state),('District / city',district),('Full address',address)])
      Padding(padding:const EdgeInsets.only(top:12),child:TextField(controller:e.$2,maxLines:e.$1=='Full address'?3:1,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
    const SizedBox(height:16),FilledButton(onPressed:saving?null:()async{if(store.text.trim().isEmpty||owner.text.trim().isEmpty)return;setState(()=>saving=true);try{final logoUrl=await uploadLogo();await db.from('seller_profiles').update({'store_name':store.text.trim(),'owner_name':owner.text.trim(),'state':state.text.trim(),'district':district.text.trim(),'address':address.text.trim(),'logo_url':logoUrl}).eq('id',widget.seller['id']);if(mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Store settings updated')));Navigator.pop(context);}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Update failed: $e')));}finally{if(mounted)setState(()=>saving=false);}},child:Text(saving?'Saving...':'Save store settings')),
  ]));
}

class SellerOrdersPage extends StatefulWidget {
  const SellerOrdersPage({super.key,required this.orders});
  final List<Map<String,dynamic>> orders;
  @override State<SellerOrdersPage> createState()=>_SellerOrdersPageState();
}
class _SellerOrdersPageState extends State<SellerOrdersPage>{
  Future<void> update(String orderId,String status)async{try{await Supabase.instance.client.rpc('update_seller_order_fulfilment',params:{'p_order_id':orderId,'p_status':status});if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Order updated: $status')));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Update failed: $e')));}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Orders & fulfilment')),body:widget.orders.isEmpty?const Center(child:Text('No customer orders yet')):ListView.builder(padding:const EdgeInsets.all(12),itemCount:widget.orders.length,itemBuilder:(context,i){final f=widget.orders[i],order=f['orders'] is Map?f['orders'] as Map:<String,dynamic>{},address=order['delivery_address'] is Map?order['delivery_address'] as Map:<String,dynamic>{},items=order['order_items'] is List?order['order_items'] as List:[];final status=f['status'].toString();final next=switch(status){'pending'=>'confirmed','confirmed'=>'packed','packed'=>'shipped',_=>null};return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${f['order_id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),for(final item in items)Text('${(item['products'] as Map?)?['name']??'Product'} × ${item['quantity']}'),Text('Deliver to: ${address['name']??''}, ${address['district']??''}, ${address['state']??''} • ${address['pincode']??''}'),const SizedBox(height:8),Row(children:[Expanded(child:Text('Status: ${status.toUpperCase()}')),if(next!=null)FilledButton.tonal(onPressed:()=>update(f['order_id'].toString(),next),child:Text('Mark $next'))])])));}));
}
class FarmAdminPage extends StatefulWidget {
  const FarmAdminPage({super.key});
  @override
  State<FarmAdminPage> createState() => _FarmAdminPageState();
}
class _FarmAdminPageState extends State<FarmAdminPage> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> sellers, products;
  @override
  void initState() { super.initState(); refresh(); }
  void refresh() {
    sellers = db.from('seller_profiles').select('id,store_name,owner_name,state,district').eq('verification_status', 'pending').order('created_at');
    products = db.from('products').select('id,name,price,unit').eq('status', 'pending_review').order('created_at');
  }
  Future<void> moderate(String table, String id, String field, String value) async {
    try { await db.from(table).update({field: value}).eq('id', id); if (mounted) setState(refresh); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Moderation failed: ' + e.toString()))); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Admin moderation'), actions: [IconButton(onPressed: () => setState(refresh), icon: const Icon(Icons.refresh))]),
    body: FutureBuilder<List<dynamic>>(future: Future.wait([sellers, products]), builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snap.hasError) return Center(child: Text('Admin access unavailable: ' + snap.error.toString()));
      final ss = snap.data![0] as List<Map<String, dynamic>>, ps = snap.data![1] as List<Map<String, dynamic>>;
      return ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Seller applications', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        if (ss.isEmpty) const ListTile(title: Text('No pending sellers')),
        ...ss.map((s) => Card(child: ListTile(title: Text(s['store_name'].toString()), subtitle: Text(s['owner_name'].toString() + ' • ' + (s['district'] ?? '').toString() + ', ' + (s['state'] ?? '').toString()), trailing: Wrap(children: [
          IconButton(onPressed: () => moderate('seller_profiles', s['id'].toString(), 'verification_status', 'approved'), icon: const Icon(Icons.check_circle, color: Colors.green)),
          IconButton(onPressed: () => moderate('seller_profiles', s['id'].toString(), 'verification_status', 'rejected'), icon: const Icon(Icons.cancel, color: Colors.red)),
        ])))),
        const SizedBox(height: 20), const Text('Products awaiting review', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        if (ps.isEmpty) const ListTile(title: Text('No pending products')),
        ...ps.map((p) => Card(child: ListTile(title: Text(p['name'].toString()), subtitle: Text('INR ' + p['price'].toString() + ' / ' + p['unit'].toString()), trailing: Wrap(children: [
          IconButton(onPressed: () => moderate('products', p['id'].toString(), 'status', 'active'), icon: const Icon(Icons.check_circle, color: Colors.green)),
          IconButton(onPressed: () => moderate('products', p['id'].toString(), 'status', 'rejected'), icon: const Icon(Icons.cancel, color: Colors.red)),
        ])))),
      ]);
    }));
}
