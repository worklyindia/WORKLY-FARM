import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'revos_seller_tools.dart';
import 'seller_levels.dart';
import 'admin_payment_events.dart';
import 'seller_order_management.dart';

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
        p=List<Map<String,dynamic>>.from(await db.from('products').select('id,name,description,price,discount_percent,unit,available_quantity,status,image_paths,video_url,created_at,category_id,state,district,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type,shipping_speed_preference').eq('seller_id',s['id']).order('created_at',ascending:false));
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
        for(final entry in [('Store Name',store),('Owner Name',owner),('State',state),('District',district),('Full address',address)])
          Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:entry.$2,decoration:InputDecoration(labelText:entry.$1,border:const OutlineInputBorder()))),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit'))],
    ));
    if(ok!=true)return;
    if(store.text.trim().isEmpty||owner.text.trim().isEmpty){_note('Store name and owner name are required.');return;}
    try{
      await db.rpc('request_seller_reapplication',params:{
        'p_store_name':store.text.trim(),'p_owner_name':owner.text.trim(),'p_state':state.text.trim(),
        'p_district':district.text.trim(),'p_address':address.text.trim(),
      });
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
      final pending=seller!['verification_status']=='pending' && seller!['is_suspended']!=true;
      return Scaffold(appBar:AppBar(title:const Text('Seller application')),body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
        Icon(locked?Icons.lock_clock:Icons.hourglass_top,size:52),
        const SizedBox(height:12),
        Text(locked?'Seller access removed':'Application ${seller!['verification_status']}',style:const TextStyle(fontWeight:FontWeight.w900)),
        Text(seller!['store_name'].toString()),
        if(locked)Text('You can apply again after ${until.toLocal().toString().split('.').first}'),
        if(!locked&&!pending)FilledButton(onPressed:apply,child:const Text('Apply again')),
        if(pending)const Text('Your application is under review. Please wait for admin approval.'),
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
        _tile(Icons.receipt_long_outlined,'Orders & Refunds','Manage orders, packing details, delivery and refunds',()=>open(SellerOrderManagementPage(sellerId:seller!['id'].toString()))),
        _tile(Icons.account_balance_wallet_outlined,'Wallet','Available Balance, Sale Credits And Delivery Charges',()=>open(SellerWalletPage(sellerId:seller!['id'].toString()))),
        _tile(Icons.insights_outlined,'Seller Growth','Sales performance by date range',()=>open(const RevosSellerToolsPage())),
        _tile(Icons.workspace_premium_outlined,'Performance','Orders, Refunds, Ratings And Level Progress',()=>open(SellerLevelPage(sellerId:seller!['id'].toString(),storeName:seller!['store_name']?.toString(),logoUrl:seller!['logo_url']?.toString()))),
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
    Text('MRP  ₹${(product['price'] as num? ?? 0).toStringAsFixed(2)} / ${product['unit']}',style:Theme.of(context).textTheme.bodyMedium?.copyWith(decoration:TextDecoration.lineThrough)),
    Text('Selling Price  ₹${((product['price'] as num? ?? 0)*(1-((product['discount_percent'] as num? ?? 0)/100))).toStringAsFixed(2)}',style:Theme.of(context).textTheme.titleLarge?.copyWith(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w900)),
    Text('Discount ${product['discount_percent']??0}% • You Save ₹${((product['price'] as num? ?? 0)*((product['discount_percent'] as num? ?? 0)/100)).toStringAsFixed(2)}',style:TextStyle(color:Theme.of(context).colorScheme.tertiary,fontWeight:FontWeight.w700)),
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
class _SellerPhoto {
  _SellerPhoto({this.url,this.file});
  String? url;
  XFile? file;
  String get key => url ?? file!.path;
}

class _SellerProductEditorPageState extends State<SellerProductEditorPage>{
  final db=Supabase.instance.client;
  late final name=TextEditingController(text:widget.product?['name']?.toString()??''),description=TextEditingController(text:widget.product?['description']?.toString()??''),price=TextEditingController(text:widget.product?['price']?.toString()??''),discount=TextEditingController(text:(widget.product?['discount_percent']??0).toString()),stock=TextEditingController(text:widget.product?['available_quantity']?.toString()??'');
  late final shippingWeight=TextEditingController(text:widget.product?['shipping_weight_kg']?.toString()??''),shippingLength=TextEditingController(text:widget.product?['shipping_length_cm']?.toString()??''),shippingBreadth=TextEditingController(text:widget.product?['shipping_breadth_cm']?.toString()??''),shippingHeight=TextEditingController(text:widget.product?['shipping_height_cm']?.toString()??'');
  List<Map<String,dynamic>> categories=[];
  String? categoryId;
  String unit='kg';
  String packageType='separate_packages';
  String deliverySpeed='standard';
  final List<_SellerPhoto> photos=[];
  XFile? newVideo;
  bool removeVideo=false,loading=true,saving=false,pickingMedia=false;
  String? get oldVideoUrl => widget.product?['video_url']?.toString();
  @override void initState(){super.initState();for(final url in List<String>.from(widget.product?['image_paths']??[])){photos.add(_SellerPhoto(url:url));}categoryId=widget.product?['category_id']?.toString();unit=widget.product?['unit']?.toString()??'kg';packageType=widget.product?['shipping_package_type']?.toString()??'separate_packages';deliverySpeed=widget.product?['shipping_speed_preference']?.toString()??'normal';load();_recoverLostMedia();}
  Future<void> _recoverLostMedia()async{
    try{
      final response=await ImagePicker().retrieveLostData();
      if(response.isEmpty||!mounted)return;
      final recovered=response.files??(response.file==null?<XFile>[]:[response.file!]);
      if(recovered.isEmpty)return;
      final images=recovered.where((f)=>!f.mimeType.toString().startsWith('video/')).take(5-photos.length);
      for(final file in images){photos.add(_SellerPhoto(file:file));}
      final videos=recovered.where((f)=>f.mimeType.toString().startsWith('video/'));
      if(videos.isNotEmpty){newVideo=videos.first;removeVideo=true;}
      if(mounted)setState((){});
    }catch(_){}
  }
  void _note(String message){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));}
  @override void dispose(){name.dispose();description.dispose();price.dispose();discount.dispose();stock.dispose();shippingWeight.dispose();shippingLength.dispose();shippingBreadth.dispose();shippingHeight.dispose();super.dispose();}
  Future<void> load()async{try{final c=await db.from('categories').select('id,name').eq('is_active',true).order('sort_order');if(mounted)setState(() { categories=List<Map<String,dynamic>>.from(c); loading=false; });}catch(e){if(mounted)setState(()=>loading=false);}}
  Future<XFile?> cropPhoto(XFile file)async{
    final cropped=await ImageCropper().cropImage(
      sourcePath:file.path,
      aspectRatio:const CropAspectRatio(ratioX:1,ratioY:1),
      compressFormat:ImageCompressFormat.jpg,
      compressQuality:82,
      maxWidth:1200,
      maxHeight:1200,
      uiSettings:[AndroidUiSettings(
        toolbarTitle:'Crop Product Photo',
        toolbarColor:const Color(0xFF0E1013),
        toolbarWidgetColor:const Color(0xFFF2F2EF),
        statusBarLight:false,
        navBarLight:false,
        backgroundColor:const Color(0xFF0E1013),
        activeControlsWidgetColor:const Color(0xFF98D8A7),
        lockAspectRatio:true,
        initAspectRatio:CropAspectRatioPreset.square,
      )],
    );
    return cropped==null?null:XFile(cropped.path);
  }
  Future<void> pickImages()async{
    if(pickingMedia)return;
    final remaining=5-photos.length;
    if(remaining<=0){_note('Maximum 5 product photos allowed. Remove a photo to add another.');return;}
    setState(()=>pickingMedia=true);
    try{
      final files=await ImagePicker().pickMultiImage(imageQuality:82,maxWidth:1600,maxHeight:1600,requestFullMetadata:false);
      if(files.isEmpty)return;
      for(final file in files.take(remaining)){final cropped=await cropPhoto(file);if(cropped!=null)photos.add(_SellerPhoto(file:cropped));}
      if(mounted)setState((){});
    }on PlatformException catch(e){_note('Photo picker could not open (${e.code}). Please try again.');}
    catch(_){_note('Could not select photos. Please try again.');}
    finally{if(mounted)setState(()=>pickingMedia=false);}
  }
  Future<void> replacePhoto(int index)async{
    if(pickingMedia)return;
    setState(()=>pickingMedia=true);
    try{
      final file=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:82,maxWidth:1600,maxHeight:1600,requestFullMetadata:false);
      if(file==null)return;
      final cropped=await cropPhoto(file);
      if(cropped!=null&&mounted)setState(()=>photos[index]=_SellerPhoto(file:cropped));
    }on PlatformException catch(e){_note('Photo picker could not open (${e.code}). Please try again.');}
    catch(_){_note('Could not replace photo. Please try again.');}
    finally{if(mounted)setState(()=>pickingMedia=false);}
  }
  Future<void> pickVideo({bool replace=false})async{
    if(pickingMedia)return;
    final hasVideo=(oldVideoUrl!=null&&oldVideoUrl!.isNotEmpty&&!removeVideo)||newVideo!=null;
    if(hasVideo&&!replace){_note('One product video is allowed. Use Replace Video to change it.');return;}
    setState(()=>pickingMedia=true);
    try{
      final file=await ImagePicker().pickVideo(source:ImageSource.gallery,maxDuration:const Duration(minutes:1));
      if(file!=null&&mounted)setState((){newVideo=file;removeVideo=true;});
    }on PlatformException catch(e){_note('Video picker could not open (${e.code}). Please try again.');}
    catch(_){_note('Could not select video. Please try again.');}
    finally{if(mounted)setState(()=>pickingMedia=false);}
  }
  String? _storagePath(String? url,String bucket){
    if(url==null||url.isEmpty)return null;
    try{final segments=Uri.parse(url).pathSegments;final marker=segments.indexOf(bucket);if(marker<0||marker+1>=segments.length)return null;return segments.skip(marker+1).map(Uri.decodeComponent).join('/');}catch(_){return null;}
  }
  Future<void> _removeStored(String bucket,String? url)async{
    final path=_storagePath(url,bucket);if(path==null)return;
    try{await db.storage.from(bucket).remove([path]);}catch(_){/* Keep the saved product intact if storage cleanup fails. */}
  }
  Future<void> save()async{
    final p=num.tryParse(price.text.trim()),d=num.tryParse(discount.text.trim()),q=num.tryParse(stock.text.trim());
    final sw=num.tryParse(shippingWeight.text.trim()),sl=num.tryParse(shippingLength.text.trim()),sb=num.tryParse(shippingBreadth.text.trim()),sh=num.tryParse(shippingHeight.text.trim());
    if(name.text.trim().isEmpty||p==null||p<=0||d==null||d<0||d>90||q==null||q<0||sw==null||sw<=0||sl==null||sl<=0||sb==null||sb<=0||sh==null||sh<=0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Enter valid product, price, stock and all four packed shipping measurements.')));return;}
    setState(()=>saving=true);
    try{
      final user=db.auth.currentUser!;
      final seller=await db.from('seller_profiles').select('id,state,district').eq('user_id',user.id).single();
      final originalImages=List<String>.from(widget.product?['image_paths']??[]);
      final images=<String>[];
      for(final photo in photos){
        if(photo.url!=null){images.add(photo.url!);continue;}
        final file=photo.file!;
        final path='${user.id}/${DateTime.now().microsecondsSinceEpoch}_${images.length}.jpg';
        await db.storage.from('product-images').upload(path,File(file.path),fileOptions:const FileOptions(contentType:'image/jpeg'));
        images.add(db.storage.from('product-images').getPublicUrl(path));
      }
      String? videoUrl=removeVideo?null:oldVideoUrl;
      if(newVideo!=null){
        final ext=newVideo!.name.split('.').last.toLowerCase();
        final safeExt=['mp4','mov','webm'].contains(ext)?ext:'mp4';
        final mime=safeExt=='mov'?'video/quicktime':safeExt=='webm'?'video/webm':'video/mp4';
        final path='${user.id}/${DateTime.now().microsecondsSinceEpoch}.$safeExt';
        await db.storage.from('product-videos').upload(path,File(newVideo!.path),fileOptions:FileOptions(contentType:mime));
        videoUrl=db.storage.from('product-videos').getPublicUrl(path);
      }
      final values={'name':name.text.trim(),'description':description.text.trim(),'category_id':categoryId,'price':p,'discount_percent':d,'unit':unit,'available_quantity':q,'state':seller['state'],'district':seller['district'],'image_paths':images,'video_url':videoUrl,'shipping_weight_kg':sw,'shipping_length_cm':sl,'shipping_breadth_cm':sb,'shipping_height_cm':sh,'shipping_package_type':packageType,'shipping_speed_preference':deliverySpeed};
      if(widget.product==null){await db.from('products').insert({...values,'seller_id':seller['id'],'status':'pending_review'});}
      else{await db.from('products').update({...values,'status':'pending_review'}).eq('id',widget.product!['id']).eq('seller_id',seller['id']);}
      final retained=images.toSet();
      for(final oldUrl in originalImages){if(!retained.contains(oldUrl))await _removeStored('product-images',oldUrl);}
      if(oldVideoUrl!=null&&oldVideoUrl!=videoUrl)await _removeStored('product-videos',oldVideoUrl);
      if(mounted){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(widget.product==null?'Product submitted for approval':'Product updated and sent for review')));Navigator.pop(context);}
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Save failed: $e')));}
    finally{if(mounted)setState(()=>saving=false);}
  }
  Widget _photoTile(int index){
    final photo=photos[index];
    return SizedBox(width:112,child:Column(mainAxisSize:MainAxisSize.min,children:[
      Stack(children:[
        GestureDetector(onTap:()=>replacePhoto(index),child:ClipRRect(borderRadius:BorderRadius.circular(12),child:photo.url!=null?Image.network(photo.url!,width:112,height:104,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(width:112,height:104,color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.broken_image))):Image.file(File(photo.file!.path),width:112,height:104,fit:BoxFit.cover))),
        Positioned(left:5,top:5,child:CircleAvatar(radius:13,backgroundColor:Colors.black87,child:Text('${index+1}',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w800,fontSize:12)))),
        Positioned(right:0,top:0,child:IconButton(visualDensity:VisualDensity.compact,onPressed:()=>setState(()=>photos.removeAt(index)),icon:const Icon(Icons.delete,color:Colors.red),style:IconButton.styleFrom(backgroundColor:Colors.black87))),
      ]),

    ]));
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(widget.product==null?'New product':'Edit product')),body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
    TextField(controller:name,decoration:const InputDecoration(labelText:'Product name',border:OutlineInputBorder())),
    const SizedBox(height:12),TextField(controller:description,maxLines:4,decoration:const InputDecoration(labelText:'Description',border:OutlineInputBorder())),
    const SizedBox(height:12),DropdownButtonFormField<String>(value:categoryId,decoration:const InputDecoration(labelText:'Category',border:OutlineInputBorder()),items:categories.map((c)=>DropdownMenuItem(value:c['id'].toString(),child:Text(c['name'].toString()))).toList(),onChanged:(v)=>setState(()=>categoryId=v)),
    const SizedBox(height:12),Text('Product Photos (${photos.length}/5)',style:const TextStyle(fontWeight:FontWeight.w800)),
    const SizedBox(height:8),
    if(photos.isNotEmpty)SizedBox(height:150,child:ReorderableListView(
      scrollDirection:Axis.horizontal,
      buildDefaultDragHandles:false,
      onReorder:(oldIndex,newIndex){setState((){if(newIndex>oldIndex)newIndex--;final item=photos.removeAt(oldIndex);photos.insert(newIndex,item);});},
      children:[for(var i=0;i<photos.length;i++)ReorderableDelayedDragStartListener(key:ValueKey(photos[i].key),index:i,child:Padding(padding:const EdgeInsets.only(right:8),child:_photoTile(i)))],
    )),
    SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:photos.length<5&&!pickingMedia?pickImages:null,icon:const Icon(Icons.photo_library_outlined),label:const Text('Add Photos'))),
    const SizedBox(height:12),
    Text('Product Video (${(newVideo!=null||(oldVideoUrl!=null&&oldVideoUrl!.isNotEmpty&&!removeVideo))?1:0}/1)',style:const TextStyle(fontWeight:FontWeight.w800)),
    const Text('One Video • Maximum 1 Minute'),
    if(newVideo!=null)ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.video_file_outlined),title:Text(newVideo!.name,maxLines:1,overflow:TextOverflow.ellipsis),subtitle:const Text('New video selected')),
    if(oldVideoUrl!=null&&oldVideoUrl!.isNotEmpty&&!removeVideo&&newVideo==null)const ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.video_library_outlined),title:Text('Existing Product Video'),subtitle:Text('Video is saved with this product')),
    SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:pickingMedia?null:()=>pickVideo(replace:(newVideo!=null||(oldVideoUrl!=null&&oldVideoUrl!.isNotEmpty&&!removeVideo))),icon:const Icon(Icons.video_library_outlined),label:Text((newVideo!=null||(oldVideoUrl!=null&&oldVideoUrl!.isNotEmpty&&!removeVideo))?'Replace Video':'Add Video'))),
    if(newVideo!=null||(oldVideoUrl!=null&&oldVideoUrl!.isNotEmpty&&!removeVideo))Center(child:TextButton.icon(onPressed:()=>setState((){newVideo=null;removeVideo=true;}),icon:const Icon(Icons.delete_outline),label:const Text('Delete'))),
    const SizedBox(height:12),TextField(controller:price,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'MRP / Original Price (₹)',helperText:'Enter the original price before discount.',border:OutlineInputBorder()),onChanged:(_)=>setState((){})),
    const SizedBox(height:12),TextField(controller:discount,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Discount (%)',helperText:'Enter 0 to 90. Selling price and savings are calculated automatically.',suffixText:'%',border:OutlineInputBorder()),onChanged:(_)=>setState((){})),
    Builder(builder:(context){final mrp=num.tryParse(price.text.trim())??0;final off=(num.tryParse(discount.text.trim())??0).clamp(0,90);final sale=mrp*(1-off/100);final saved=mrp-sale;return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Customer Price Preview',style:TextStyle(fontWeight:FontWeight.w800)),const SizedBox(height:6),Row(children:[Text('₹${sale.toStringAsFixed(2)}',style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900)),const SizedBox(width:8),Text('₹${mrp.toStringAsFixed(2)}',style:const TextStyle(decoration:TextDecoration.lineThrough,color:Colors.grey)),const Spacer(),if(off>0)Text('${off.toStringAsFixed(0)}% OFF',style:const TextStyle(color:Colors.green,fontWeight:FontWeight.w900))]),Text('You Save ₹${saved.toStringAsFixed(2)}',style:const TextStyle(color:Colors.green,fontWeight:FontWeight.w700))])));}),
    const SizedBox(height:12),Row(children:[Expanded(child:TextField(controller:stock,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Stock quantity',border:OutlineInputBorder()))),const SizedBox(width:10),Expanded(child:DropdownButtonFormField<String>(value:unit,decoration:const InputDecoration(labelText:'Unit'),items:['kg','quintal','tonne','piece','bag','litre'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>setState(()=>unit=v??'kg')))]),
    const SizedBox(height:20),const Text('Delivery Speed Preference',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
    const Text('Choose the delivery target for this product. Actual service and ETA depend on the customer PIN code and available courier options. No delivery time is guaranteed.',style:TextStyle(fontSize:12)),
    RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'same_day',groupValue:deliverySpeed,onChanged:(v)=>setState(()=>deliverySpeed=v!),title:const Text('Same-Day Delivery'),subtitle:const Text('Only couriers showing delivery within the same day.')),
    RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'next_day',groupValue:deliverySpeed,onChanged:(v)=>setState(()=>deliverySpeed=v!),title:const Text('Next-Day Delivery'),subtitle:const Text('Only couriers showing delivery by the next day.')),
    RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'express',groupValue:deliverySpeed,onChanged:(v)=>setState(()=>deliverySpeed=v!),title:const Text('Express Delivery'),subtitle:const Text('Prefer eligible couriers with an ETA of up to 3 days.')),
    RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'standard',groupValue:deliverySpeed,onChanged:(v)=>setState(()=>deliverySpeed=v!),title:const Text('Standard Delivery'),subtitle:const Text('Prefer eligible couriers with an ETA of up to 5 days.')),
    RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'economy',groupValue:deliverySpeed,onChanged:(v)=>setState(()=>deliverySpeed=v!),title:const Text('Economy Delivery'),subtitle:const Text('Choose the lowest available delivery charge.')),
    const Text('If the selected speed is unavailable for a PIN code, checkout will show that delivery is unavailable instead of silently downgrading the speed.',style:TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
    Card(child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:12),leading:const Icon(Icons.info_outline),title:const Text('Delivery Charges & Service Details',style:TextStyle(fontWeight:FontWeight.w800)),subtitle:const Text('View live courier rates, estimated delivery and service options'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SellerDeliveryChargesPage(productId:widget.product?['id']?.toString(),weight:shippingWeight.text,length:shippingLength.text,breadth:shippingBreadth.text,height:shippingHeight.text,packageType:packageType,speed:deliverySpeed))))),
    const SizedBox(height:12),const Text('Shipping Package Details',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
    const SizedBox(height:8),const Text('How Will You Pack Multiple Ordered Quantities?',style:TextStyle(fontWeight:FontWeight.w800)),
    RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'single_package',groupValue:packageType,onChanged:(v)=>setState(()=>packageType=v!),title:const Text('Single Package'),subtitle:const Text('Pack the full ordered quantity together in one parcel.')),
    RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'separate_packages',groupValue:packageType,onChanged:(v)=>setState(()=>packageType=v!),title:const Text('Separate Packages'),subtitle:const Text('Pack each unit separately. Quantity 3 = 3 parcels.')),
    const Text('Enter actual packed weight for one unit and the outer parcel dimensions. For Single Package, weight is multiplied by ordered quantity and these dimensions are used for the combined parcel. For Separate Packages, each unit uses these measurements.',style:TextStyle(fontSize:12)),
    const SizedBox(height:10),TextField(controller:shippingWeight,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Packed Weight (Kg)',hintText:'Example: 1.250',border:OutlineInputBorder())),
    const SizedBox(height:10),Row(children:[Expanded(child:TextField(controller:shippingLength,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Length (Cm)',border:OutlineInputBorder()))),const SizedBox(width:8),Expanded(child:TextField(controller:shippingBreadth,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Width (Cm)',border:OutlineInputBorder()))),const SizedBox(width:8),Expanded(child:TextField(controller:shippingHeight,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Height (Cm)',border:OutlineInputBorder())))]),
    const SizedBox(height:12),FilledButton.icon(onPressed:saving?null:save,icon:const Icon(Icons.save_outlined),label:Text(saving?'Saving...':'Save product')),
  ]));
}

class SellerDeliveryChargesPage extends StatefulWidget {
  const SellerDeliveryChargesPage({super.key,this.productId,this.weight='',this.length='',this.breadth='',this.height='',this.packageType='separate_packages',this.speed='normal'});
  final String? productId; final String weight,length,breadth,height,packageType,speed;
  @override State<SellerDeliveryChargesPage> createState()=>_SellerDeliveryChargesPageState();
}
class _SellerDeliveryChargesPageState extends State<SellerDeliveryChargesPage>{
  final pin=TextEditingController(); bool loading=false; String? error; List<Map<String,dynamic>> options=[]; Map<String,dynamic>? summary;
  @override void dispose(){pin.dispose();super.dispose();}
  Future<void> calculate()async{
    if(!RegExp(r'^[1-9][0-9]{5}
  const SellerStoreSettingsPage({super.key,required this.seller});
  final Map<String,dynamic> seller;
  @override State<SellerStoreSettingsPage> createState()=>_SellerStoreSettingsPageState();
}
class _SellerStoreSettingsPageState extends State<SellerStoreSettingsPage>{
  final db=Supabase.instance.client;
  late final store=TextEditingController(text:widget.seller['store_name']?.toString()??''),owner=TextEditingController(text:widget.seller['owner_name']?.toString()??''),state=TextEditingController(text:widget.seller['state']?.toString()??''),district=TextEditingController(text:widget.seller['district']?.toString()??''),address=TextEditingController(text:widget.seller['address']?.toString()??'');
  late final pickupName=TextEditingController(text:widget.seller['pickup_contact_name']?.toString()??widget.seller['owner_name']?.toString()??''),pickupPhone=TextEditingController(text:widget.seller['pickup_phone']?.toString()??''),pickupEmail=TextEditingController(text:widget.seller['pickup_email']?.toString()??''),pickupLine1=TextEditingController(text:widget.seller['pickup_address_line1']?.toString()??widget.seller['address']?.toString()??''),pickupLine2=TextEditingController(text:widget.seller['pickup_address_line2']?.toString()??''),pickupLandmark=TextEditingController(text:widget.seller['pickup_landmark']?.toString()??''),pickupCity=TextEditingController(text:widget.seller['pickup_city']?.toString()??widget.seller['district']?.toString()??''),pickupDistrict=TextEditingController(text:widget.seller['pickup_district']?.toString()??widget.seller['district']?.toString()??''),pickupState=TextEditingController(text:widget.seller['pickup_state']?.toString()??widget.seller['state']?.toString()??''),pickupPin=TextEditingController(text:widget.seller['pickup_pincode']?.toString()??'');
  XFile? logo; bool saving=false; final String deliveryPayer='seller';
  @override void dispose(){for(final c in [store,owner,state,district,address,pickupName,pickupPhone,pickupEmail,pickupLine1,pickupLine2,pickupLandmark,pickupCity,pickupDistrict,pickupState,pickupPin]){c.dispose();}super.dispose();}
  Future<void> pickLogo()async{final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:86,maxWidth:1200);if(f!=null&&mounted)setState(()=>logo=f);}
  Future<String?> uploadLogo()async{if(logo==null)return widget.seller['logo_url']?.toString();final user=db.auth.currentUser!;final path='${user.id}/seller-logo-${DateTime.now().microsecondsSinceEpoch}.jpg';await db.storage.from('product-images').upload(path,File(logo!.path),fileOptions:const FileOptions(contentType:'image/jpeg'));return db.storage.from('product-images').getPublicUrl(path);}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Store & Pickup Settings')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Store Logo',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    Center(child:Column(children:[CircleAvatar(radius:48,backgroundImage:logo!=null?FileImage(File(logo!.path)):((widget.seller['logo_url']?.toString().isNotEmpty??false)?NetworkImage(widget.seller['logo_url'].toString()) as ImageProvider:null),child:logo==null&&(widget.seller['logo_url']==null)?const Icon(Icons.storefront,size:38):null),const SizedBox(height:8),OutlinedButton.icon(onPressed:pickLogo,icon:const Icon(Icons.upload_outlined),label:Text(logo==null?'Upload Store Logo':'Change Store Logo'))])),
    const SizedBox(height:18),const Text('Business Profile',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    Padding(padding:const EdgeInsets.only(top:12),child:Text('Seller ID: ${widget.seller['seller_code']??'Not Assigned'}',style:const TextStyle(fontWeight:FontWeight.w700))),
    for(final e in [('Store Name',store),('Owner Name',owner),('State',state),('District / City',district),('Business Address',address)])Padding(padding:const EdgeInsets.only(top:12),child:TextField(controller:e.$2,maxLines:e.$1=='Business Address'?3:1,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
    const SizedBox(height:22),const Text('Delivery Charge Payment',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    const ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.local_shipping_outlined),title:Text('Seller Pays'),subtitle:Text('Customers Get Free Delivery. Delivery Charges Are Deducted From Seller Settlement.')),
    const SizedBox(height:22),const Text('Delivery Pickup Address',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    const Text('The Delivery Partner Will Pick Up Parcels From This Address. Complete And Verify All Contact And Address Details.',style:TextStyle(fontSize:12)),
    for(final e in [('Pickup Contact Name',pickupName),('Pickup Mobile Number',pickupPhone),('Pickup Email',pickupEmail),('House / Street / Village',pickupLine1),('Area / Address Line 2',pickupLine2),('Landmark',pickupLandmark),('City',pickupCity),('District',pickupDistrict),('State',pickupState),('6-Digit PIN Code',pickupPin)])Padding(padding:const EdgeInsets.only(top:12),child:TextField(controller:e.$2,keyboardType:e.$1.contains('mobile')||e.$1.contains('PIN')?TextInputType.phone:TextInputType.text,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
    const SizedBox(height:10),Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(12)),child:Text('Delivery Pickup Location: ${widget.seller['shiprocket_pickup_location_name']??'Not Connected Yet'}\nVerification: ${widget.seller['pickup_address_verified']==true?'Verified':'Pending Delivery Verification'}',style:const TextStyle(fontSize:12))),
    const SizedBox(height:18),FilledButton(onPressed:saving?null:()async{
      if(store.text.trim().isEmpty||owner.text.trim().isEmpty)return;
      final anyPickup=[pickupName,pickupPhone,pickupEmail,pickupLine1,pickupLine2,pickupLandmark,pickupCity,pickupDistrict,pickupState,pickupPin].any((c)=>c.text.trim().isNotEmpty);
      if(anyPickup&&([pickupName,pickupPhone,pickupEmail,pickupLine1,pickupCity,pickupDistrict,pickupState,pickupPin].any((c)=>c.text.trim().isEmpty)||!RegExp(r'^[0-9]{6}$').hasMatch(pickupPin.text.trim())||!RegExp(r'^[6-9][0-9]{9}$').hasMatch(pickupPhone.text.trim())||!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(pickupEmail.text.trim()))){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Complete Pickup Contact, Valid Mobile And Email, Full Address, City, District, State And 6-Digit PIN.')));return;}
      setState(()=>saving=true);try{final logoUrl=await uploadLogo();await db.from('seller_profiles').update({'store_name':store.text.trim(),'owner_name':owner.text.trim(),'state':state.text.trim(),'district':district.text.trim(),'address':address.text.trim(),'logo_url':logoUrl,'pickup_contact_name':pickupName.text.trim(),'pickup_phone':pickupPhone.text.trim(),'pickup_email':pickupEmail.text.trim(),'pickup_address_line1':pickupLine1.text.trim(),'pickup_address_line2':pickupLine2.text.trim(),'pickup_landmark':pickupLandmark.text.trim(),'pickup_city':pickupCity.text.trim(),'pickup_district':pickupDistrict.text.trim(),'pickup_state':pickupState.text.trim(),'pickup_pincode':pickupPin.text.trim(),'pickup_address_verified':false,'delivery_charge_payer':deliveryPayer}).eq('id',widget.seller['id']);if(mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Store And Pickup Details Saved. Delivery Pickup Verification Is Still Required.')));Navigator.pop(context);}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Update Failed: $e')));}finally{if(mounted)setState(()=>saving=false);}
    },child:Text(saving?'Saving...':'Save Store & Pickup Details')),
  ]));
}

class SellerOrdersPage extends StatefulWidget {
  const SellerOrdersPage({super.key,required this.orders});
  final List<Map<String,dynamic>> orders;
  @override State<SellerOrdersPage> createState()=>_SellerOrdersPageState();
}
class _SellerOrdersPageState extends State<SellerOrdersPage>{
  @override Widget build(BuildContext context)=>Scaffold(
    appBar: AppBar(title: const Text('Orders')),
    body: widget.orders.isEmpty
        ? const Center(child: Text('No Customer Orders Yet'))
        : ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: widget.orders.length,
            itemBuilder: (context, i) {
              final f = widget.orders[i];
              final order = f['orders'] is Map ? f['orders'] as Map : <String,dynamic>{};
              final address = order['delivery_address'] is Map ? order['delivery_address'] as Map : <String,dynamic>{};
              final items = order['order_items'] is List ? order['order_items'] as List : [];
              final status = (f['status'] ?? 'Processing').toString();
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Order #${f['order_id'].toString().substring(0,8)}', style: const TextStyle(fontWeight: FontWeight.w900)),
                      for (final item in items)
                        Text('${(item['products'] as Map?)?['name'] ?? 'Product'} × ${item['quantity']}'),
                      Text('Deliver To: ${address['name'] ?? ''}, ${address['district'] ?? ''}, ${address['state'] ?? ''} • ${address['pincode'] ?? ''}'),
                      const SizedBox(height: 8),
                      Row(children: [
                        const Icon(Icons.local_shipping_outlined, size: 18),
                        const SizedBox(width: 6),
                        Expanded(child: Text('Delivery Status: ${status.toUpperCase()}')),
                        const Icon(Icons.lock_outline, size: 16),
                      ]),
                      const SizedBox(height: 4),
                      Text('Delivery Status Is Updated Automatically By The Delivery Service.', style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              );
            },
          ),
  );
}

class FarmAdminPage extends StatefulWidget {
  const FarmAdminPage({super.key});
  @override State<FarmAdminPage> createState()=>_FarmAdminPageState();
}

class _FarmAdminPageState extends State<FarmAdminPage> with SingleTickerProviderStateMixin {
  final db=Supabase.instance.client;
  final search=TextEditingController();
  late TabController tabs;
  late Future<List<dynamic>> future;
  @override void initState(){super.initState();tabs=TabController(length:10,vsync:this);refresh();}
  @override void dispose(){tabs.dispose();search.dispose();super.dispose();}
  void refresh(){future=_loadDashboard();}
  Future<List<dynamic>> _loadDashboard()async{
    try{await db.rpc('admin_cleanup_expired_seller_products');}catch(_){}
    return Future.wait([
    db.from('seller_profiles').select('id,user_id,store_name,owner_name,state,district,address,logo_url,verification_status,is_suspended,reapply_after,created_at,profiles!seller_profiles_user_id_fkey(full_name,phone),products(id,name,price,unit,status,image_paths,discount_percent,categories(name))').order('created_at',ascending:false),
    db.from('products').select('id,seller_id,name,description,price,unit,available_quantity,status,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name)').eq('status','pending_review').order('created_at',ascending:false),
    db.from('categories').select('*').order('sort_order'),
  ]);}
  Future<void> moderateSeller(Map<String,dynamic> seller,String status)async{
    try{await db.from('seller_profiles').update({'verification_status':status}).eq('id',seller['id']);if(mounted)setState(refresh);}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Seller update failed: $e')));}
  }
  Widget sellerCard(Map<String,dynamic> seller,{required bool application}){
    final ps=seller['products'] is List?seller['products'] as List:[];
    final categories=ps.map((p)=>(p is Map && p['categories'] is Map)?p['categories']['name']?.toString():null).whereType<String>().toSet().toList();
    final profile=seller['profiles'] is Map?seller['profiles'] as Map:<String,dynamic>{};
    final logo=seller['logo_url']?.toString()??'';
    return Card(margin:const EdgeInsets.only(bottom:10),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      ListTile(contentPadding:EdgeInsets.zero,leading:CircleAvatar(radius:26,backgroundImage:logo.isNotEmpty?NetworkImage(logo):null,child:logo.isEmpty?const Icon(Icons.storefront):null),title:Text(seller['store_name']?.toString()??'Store',style:const TextStyle(fontWeight:FontWeight.w900)),subtitle:Text('${seller['owner_name']??''} • ${profile['phone']??''} • ${seller['district']??''}, ${seller['state']??''}'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>AdminSellerDetailPage(seller:seller))).then((_)=>setState(refresh))),
      Wrap(spacing:6,runSpacing:6,children:categories.map((c)=>Chip(label:Text(c),visualDensity:VisualDensity.compact)).toList()),
      Text('${ps.length} products • ${seller['verification_status']} ${seller['is_suspended']==true?'• Removed':''}',style:Theme.of(context).textTheme.bodySmall),
      if(application)Row(children:[
        Expanded(child:FilledButton.icon(onPressed:()=>moderateSeller(seller,'approved'),icon:const Icon(Icons.check),label:const Text('Approve'))),
        const SizedBox(width:8),Expanded(child:OutlinedButton.icon(onPressed:()=>moderateSeller(seller,'rejected'),icon:const Icon(Icons.close),label:const Text('Reject'))),
      ]),
    ])));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Admin Moderation'),actions:[IconButton(onPressed:()=>setState(refresh),icon:const Icon(Icons.refresh))],bottom:TabBar(controller:tabs,isScrollable:true,tabAlignment:TabAlignment.start,padding:EdgeInsets.zero,labelPadding:const EdgeInsets.symmetric(horizontal:14),indicatorPadding:EdgeInsets.zero,tabs:const[
      Tab(text:'Applications'),Tab(text:'Approved'),Tab(text:'Rejected'),Tab(text:'Removed'),Tab(text:'Products'),Tab(text:'Categories'),Tab(text:'Auth Users'),Tab(text:'Refunds'),Tab(text:'Razorpay Events'),Tab(text:'Shiprocket Events'),
    ])),
    body:FutureBuilder<List<dynamic>>(future:future,builder:(context,snap){
      if(snap.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(snap.hasError)return Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('Admin access unavailable: ${snap.error}')));
      final sellers=List<Map<String,dynamic>>.from(snap.data![0] as List);
      final products=List<Map<String,dynamic>>.from(snap.data![1] as List);
      final categories=List<Map<String,dynamic>>.from(snap.data![2] as List);
      return TabBarView(controller:tabs,children:[
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search seller applications',border:OutlineInputBorder()),onChanged:(_)=>setState((){})),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['verification_status']=='pending'&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:true)),
          if(sellers.where((s)=>s['verification_status']=='pending').isEmpty)const Center(child:Padding(padding:EdgeInsets.all(30),child:Text('No pending seller applications'))),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search approved sellers',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search.text=v)),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['verification_status']=='approved'&&s['is_suspended']!=true&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:false)),
          if(sellers.where((s)=>s['verification_status']=='approved'&&s['is_suspended']!=true).isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No approved sellers')),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search rejected sellers',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search.text=v)),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['verification_status']=='rejected'&&s['is_suspended']!=true&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:false)),
          if(sellers.where((s)=>s['verification_status']=='rejected'&&s['is_suspended']!=true).isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No rejected sellers')),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search removed sellers',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search.text=v)),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['is_suspended']==true&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:false)),
          if(sellers.where((s)=>s['is_suspended']==true).isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No removed sellers')),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          const Text('Products awaiting approval',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
          if(products.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No pending products')),
          ...products.map((p){final images=p['image_paths'] is List?p['image_paths'] as List:[];final cat=(p['categories'] is Map)?p['categories']['name']?.toString():'Uncategorised';return Card(child:ListTile(
            leading:images.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.network(images.first.toString(),width:58,height:58,fit:BoxFit.cover)):const CircleAvatar(child:Icon(Icons.inventory_2)),
            title:Text(p['name'].toString()),subtitle:Text('${p['seller_profiles'] is Map?p['seller_profiles']['store_name']??'Seller':'Seller'} • $cat • ₹${p['price']} / ${p['unit']}'),
            trailing:Wrap(children:[
              IconButton(onPressed:()async{await db.from('products').update({'status':'active'}).eq('id',p['id']);if(mounted)setState(refresh);},icon:const Icon(Icons.check_circle,color:Colors.green)),
              IconButton(onPressed:()async{await db.from('products').update({'status':'rejected'}).eq('id',p['id']);if(mounted)setState(refresh);},icon:const Icon(Icons.cancel,color:Colors.red)),
            ]),
          ));}),
        ]),
        AdminCategoryManagerPage(categories:categories,onChanged:()=>setState(refresh)),
        const AdminAuthUsersPage(),
        const AdminCustomerRefundsPage(),
        ListView(padding:const EdgeInsets.all(14),children:[Card(child:ListTile(leading:const Icon(Icons.credit_card_outlined),title:const Text('Razorpay Events'),subtitle:const Text('Payments, refunds, settlements and webhook events'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const AdminRazorpayEventsPage()))))]),
        ListView(padding:const EdgeInsets.all(14),children:[Card(child:ListTile(leading:const Icon(Icons.local_shipping_outlined),title:const Text('Shiprocket Events'),subtitle:const Text('Shipment, tracking, NDR, reverse pickup and wallet events'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const AdminShiprocketEventsPage()))))]),
      ]);
    }),
  );
}

class AdminCategoryManagerPage extends StatefulWidget {
  const AdminCategoryManagerPage({super.key,required this.categories,required this.onChanged});
  final List<Map<String,dynamic>> categories;final VoidCallback onChanged;
  @override State<AdminCategoryManagerPage> createState()=>_AdminCategoryManagerPageState();
}
class _AdminCategoryManagerPageState extends State<AdminCategoryManagerPage>{
  final db=Supabase.instance.client;
  Future<void> edit({Map<String,dynamic>? category})async{
    final name=TextEditingController(text:category?['name']?.toString()??'');
    final slug=TextEditingController(text:category?['slug']?.toString()??'');
    final order=TextEditingController(text:category?['sort_order']?.toString()??'0');
    XFile? image;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:Text(category==null?'Add category':'Edit category'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Category name')),
        TextField(controller:slug,decoration:const InputDecoration(labelText:'Slug')),
        TextField(controller:order,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Sort order')),
        const SizedBox(height:10),
        OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85,maxWidth:1200);if(x!=null)setDialog(()=>image=x);},icon:const Icon(Icons.upload),label:Text(image==null?'Upload category logo':'Change category logo')),
        if(image!=null)Image.file(File(image!.path),height:80),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))],
    )));
    if(ok!=true){name.dispose();slug.dispose();order.dispose();return;}
    try{
      var imageUrl=category?['image_url']?.toString();
      if(image!=null){final uid=db.auth.currentUser!.id;final path='$uid/category-${DateTime.now().microsecondsSinceEpoch}.jpg';await db.storage.from('product-images').upload(path,File(image!.path),fileOptions:const FileOptions(contentType:'image/jpeg'));imageUrl=db.storage.from('product-images').getPublicUrl(path);}
      final values={'name':name.text.trim(),'slug':slug.text.trim().isEmpty?name.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'),'-').replaceAll(RegExp(r'^-|-$'),''):slug.text.trim(),'sort_order':int.tryParse(order.text)??0,'image_url':imageUrl,'is_active':true};
      if(category==null)await db.from('categories').insert(values);else await db.from('categories').update(values).eq('id',category['id']);
      widget.onChanged();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Category save failed: $e')));}
    name.dispose();slug.dispose();order.dispose();
  }
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(14),children:[
    Row(children:[const Expanded(child:Text('Marketplace categories',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900))),FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add'))]),
    const SizedBox(height:10),
    ...widget.categories.map((c){final url=c['image_url']?.toString()??'';return Card(child:ListTile(
      leading:url.isNotEmpty?CircleAvatar(backgroundImage:NetworkImage(url)):const CircleAvatar(child:Icon(Icons.category)),
      title:Text(c['name'].toString()),subtitle:Text('Slug: ${c['slug']} • ${c['is_active']==true?'Active':'Hidden'}'),
      trailing:Wrap(children:[
        IconButton(onPressed:()=>edit(category:c),icon:const Icon(Icons.edit_outlined)),
        IconButton(onPressed:()async{final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delete category?'),content:Text('Remove ${c['name']} from the marketplace categories?'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))]));if(ok==true){try{await db.from('categories').delete().eq('id',c['id']);widget.onChanged();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Delete failed: $e')));}}},icon:const Icon(Icons.delete_outline,color:Colors.red)),
      ]),
    ));}),
  ]);
}

class AdminSellerDetailPage extends StatefulWidget {
  const AdminSellerDetailPage({super.key,required this.seller});
  final Map<String,dynamic> seller;
  @override State<AdminSellerDetailPage> createState()=>_AdminSellerDetailPageState();
}
class _AdminSellerDetailPageState extends State<AdminSellerDetailPage>{
  final db=Supabase.instance.client;
  String range='30 day';int orders=0;num sales=0;bool loading=true;List<Map<String,dynamic>> productRows=[];
  static const ranges=<String,int>{'Today':0,'7 day':7,'30 day':30,'6 Month':180,'12 Month':365};
  DateTime since(){final now=DateTime.now();return range=='Today'?DateTime(now.year,now.month,now.day):now.subtract(Duration(days:ranges[range]??30));}
  Future<void> load()async{setState(()=>loading=true);try{final r=await db.rpc('admin_get_seller_sales_summary',params:{'p_seller_id':widget.seller['id'],'p_since':since().toUtc().toIso8601String()});final row=r is List&&r.isNotEmpty?r.first as Map:{};if(mounted)setState(() { orders=(row['delivered_orders'] as num?)?.toInt()??0; sales=(row['gross_sales'] as num?)??0; loading=false; });}catch(e){if(mounted){setState(()=>loading=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Sales summary failed: $e')));}}}
  @override void initState(){super.initState();productRows=widget.seller['products'] is List?List<Map<String,dynamic>>.from(widget.seller['products']):[];load();}
  Future<void> editProduct(Map<String,dynamic> p)async{
    final name=TextEditingController(text:p['name']?.toString()??''),price=TextEditingController(text:p['price']?.toString()??''),stock=TextEditingController(text:p['available_quantity']?.toString()??'');
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Update product'),content:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:name,decoration:const InputDecoration(labelText:'Product name')),
      TextField(controller:price,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Price')),
      TextField(controller:stock,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Available stock')),
    ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))]));
    if(ok==true){try{await db.from('products').update({'name':name.text.trim(),'price':num.parse(price.text),'available_quantity':num.parse(stock.text)}).eq('id',p['id']);if(mounted)setState((){final i=productRows.indexWhere((x)=>x['id']==p['id']);if(i>=0)productRows[i]={...productRows[i],'name':name.text.trim(),'price':num.parse(price.text),'available_quantity':num.parse(stock.text)};});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Product update failed: $e')));}}
    name.dispose();price.dispose();stock.dispose();
  }
  Future<void> removeSeller()async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Remove seller for 30 days?'),content:const Text('Store products will be hidden immediately. Re-application is blocked for 30 days. Products linked to existing orders remain archived to protect order history.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Remove seller'))]));
    if(ok!=true)return;try{final until=await db.rpc('admin_remove_seller',params:{'p_seller_id':widget.seller['id']});if(mounted){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Seller removed. Reapply after ${until.toString()}')));Navigator.pop(context);}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Seller removal failed: $e')));}
  }
  @override Widget build(BuildContext context){
    final products=productRows;
    final logo=widget.seller['logo_url']?.toString()??'';
    final profile=widget.seller['profiles'] is Map?widget.seller['profiles'] as Map:<String,dynamic>{};
    return Scaffold(appBar:AppBar(title:const Text('Seller profile'),actions:[if(widget.seller['is_suspended']!=true)IconButton(onPressed:removeSeller,tooltip:'Remove seller',icon:const Icon(Icons.person_remove_alt_1,color:Colors.red))]),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        Card(child:ListTile(leading:CircleAvatar(radius:32,backgroundImage:logo.isNotEmpty?NetworkImage(logo):null,child:logo.isEmpty?const Icon(Icons.storefront):null),title:Text(widget.seller['store_name'].toString(),style:const TextStyle(fontWeight:FontWeight.w900)),subtitle:Text('${widget.seller['owner_name']} • ${profile['phone']??'No phone'} • ${widget.seller['district']}, ${widget.seller['state']}'))),
        Text('Seller status: ${widget.seller['is_suspended']==true?'Removed':'${widget.seller['verification_status']}'}'),
        const SizedBox(height:12),const Text('Sales & growth',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
        SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:ranges.keys.map((r)=>Padding(padding:const EdgeInsets.only(right:8),child:ChoiceChip(label:Text(r),selected:range==r,onSelected:(_){setState(()=>range=r);load();}))).toList())),
        Card(child:Padding(padding:const EdgeInsets.all(16),child:loading?const Center(child:CircularProgressIndicator()):Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('₹${sales.toStringAsFixed(2)}',style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),Text('$range gross sales')])),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('$orders',style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),const Text('Delivered orders')])),
        ]))),
        const SizedBox(height:12),const Text('Seller products',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
        if(products.isEmpty)const ListTile(title:Text('No products')),
        ...products.map((p){final imgs=p['image_paths'] is List?p['image_paths'] as List:[];final cat=p['categories'] is Map?p['categories']['name']?.toString()??'Uncategorised':'Uncategorised';return Card(child:Column(children:[
          ListTile(leading:imgs.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.network(imgs.first.toString(),width:60,height:60,fit:BoxFit.cover)):const CircleAvatar(child:Icon(Icons.inventory_2)),title:Text(p['name'].toString()),subtitle:Text('$cat • ₹${p['price']} / ${p['unit']} • ${p['status']}')),
          Padding(padding:const EdgeInsets.fromLTRB(12,0,12,12),child:Row(children:[
            TextButton.icon(onPressed:()=>editProduct(p),icon:const Icon(Icons.edit_outlined),label:const Text('Edit')),
            TextButton.icon(onPressed:()async{final v=TextEditingController(text:(p['discount_percent']??0).toString());final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Product discount'),content:TextField(controller:v,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(suffixText:'%')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))]));if(ok==true){try{final d=num.parse(v.text);if(d<0||d>90)throw Exception('Discount must be 0–90%.');await db.from('products').update({'discount_percent':d}).eq('id',p['id']);if(mounted)setState(()=>productRows=productRows.map((x)=>x['id']==p['id']?{...x,'discount_percent':d}:x).toList());}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Discount update failed: $e')));}}v.dispose();},icon:const Icon(Icons.local_offer_outlined),label:Text('${p['discount_percent']??0}%')),
            const Spacer(),IconButton(onPressed:()async{final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delete product?'),content:Text('Remove ${p['name']} from the marketplace? If it has order history, it will be archived instead.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))]));if(ok!=true)return;try{final deleted=await db.rpc('admin_delete_product',params:{'p_product_id':p['id']});if(mounted){setState(()=>productRows=productRows.where((x)=>x['id']!=p['id']||deleted==false).map((x)=>x['id']==p['id']?{...x,'status':'archived'}:x).toList());ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(deleted==true?'Product deleted':'Product has order history; it was archived and hidden')));}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Product remove failed: $e')));}},icon:const Icon(Icons.delete_outline,color:Colors.red),tooltip:'Delete product'),
          ])),
        ]));}),
      ]));
  }
}


class AdminAuthUsersPage extends StatefulWidget {
  const AdminAuthUsersPage({super.key});
  @override State<AdminAuthUsersPage> createState()=>_AdminAuthUsersPageState();
}
class _AdminAuthUsersPageState extends State<AdminAuthUsersPage>{
  final db=Supabase.instance.client;
  final search=TextEditingController();
  bool loading=true;
  String? error;
  List<Map<String,dynamic>> users=[];
  @override void initState(){super.initState();load();}
  @override void dispose(){search.dispose();super.dispose();}
  Future<void> load()async{
    setState(()=>loading=true);error=null;
    try{
      final response=await db.functions.invoke('admin-auth-users',body:{'action':'list'});
      if(response.status<200||response.status>=300)throw Exception(response.data?['error']??'Unable to load Auth Users');
      final data=response.data;
      users=List<Map<String,dynamic>>.from(data is Map&&data['users'] is List?data['users']:[]);
    }catch(e){error=e.toString();}
    if(mounted)setState(()=>loading=false);
  }
  @override Widget build(BuildContext context){
    final q=search.text.trim().toLowerCase();
    final filtered=users.where((u)=>(u['email']??'').toString().toLowerCase().contains(q)||(u['phone']??'').toString().toLowerCase().contains(q)||(u['full_name']??'').toString().toLowerCase().contains(q)).toList();
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(14,14,14,8),child:Row(children:[
        Expanded(child:TextField(controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search email, name or phone',border:OutlineInputBorder()),onChanged:(_)=>setState((){}))),
        const SizedBox(width:8),IconButton(onPressed:load,icon:const Icon(Icons.refresh)),
      ])),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:4),child:Align(alignment:Alignment.centerLeft,child:Text('${users.length} Auth users',style:Theme.of(context).textTheme.titleSmall))),
      Expanded(child:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('Auth Users unavailable: $error',textAlign:TextAlign.center))):filtered.isEmpty?const Center(child:Text('No matching users')):ListView.builder(padding:const EdgeInsets.all(12),itemCount:filtered.length,itemBuilder:(context,i){
        final u=filtered[i];final email=(u['email']??'').toString();final name=(u['full_name']??'').toString();final providers=u['providers'] is List?(u['providers'] as List).join(', '):'Email';
        final created=u['created_at']==null?'—':DateTime.tryParse(u['created_at'].toString())?.toLocal().toString().split('.').first??'—';
        final display=name.isNotEmpty?name:email;
        return Card(child:ListTile(
          leading:CircleAvatar(child:Text(display.isNotEmpty?display[0].toUpperCase():'U')),
          title:Text(display,style:const TextStyle(fontWeight:FontWeight.w800)),
          subtitle:Text('$email\n${u['phone']??'No phone'} • $providers\nJoined: $created',maxLines:3,overflow:TextOverflow.ellipsis),
          isThreeLine:true,
          trailing:Icon(u['banned_until']==null?Icons.verified_user_outlined:Icons.block,color:u['banned_until']==null?Colors.green:Colors.red),
        ));
      })),
    ]);
  }
}


class SellerWalletPage extends StatefulWidget {
 const SellerWalletPage({super.key,required this.sellerId}); final String sellerId;
 @override State<SellerWalletPage> createState()=>_SellerWalletPageState();
}
class _SellerWalletPageState extends State<SellerWalletPage>{
 final db=Supabase.instance.client; bool loading=true,busy=false; String? error;
 num balance=0,holdBalance=0; List<Map<String,dynamic>> transactions=[],banks=[],withdrawals=[];
 @override void initState(){super.initState();load();}
 String money(dynamic v)=>'₹${(v as num? ?? 0).toStringAsFixed(2)}';
 List<Widget> _combinedWalletHistory(){
  final entries=<Map<String,dynamic>>[
    ...withdrawals.map((w)=>{'kind':'withdrawal','row':w,'time':DateTime.tryParse(w['created_at']?.toString()??'')}),
    ...transactions.map((tx)=>{'kind':'transaction','row':tx,'time':DateTime.tryParse(tx['created_at']?.toString()??'')}),
  ]..sort((a,b)=>((b['time'] as DateTime?)??DateTime.fromMillisecondsSinceEpoch(0)).compareTo((a['time'] as DateTime?)??DateTime.fromMillisecondsSinceEpoch(0)));
  return entries.map((entry){
    final row=entry['row'] as Map<String,dynamic>;
    if(entry['kind']=='withdrawal'){
      final status=(row['status']??'pending').toString();
      final color=status=='paid'?Colors.green:status=='rejected'?Colors.red:Colors.orange;
      return Card(child:ListTile(leading:Icon(status=='paid'?Icons.check_circle:status=='rejected'?Icons.cancel:Icons.hourglass_top,color:color),title:Text('Withdrawal • ${money(row['amount'])} • ${status.toUpperCase()}'),subtitle:Text('${ist(row['created_at'])}${row['utr_reference']==null?'':'\nUTR: ${row['utr_reference']}'}${row['admin_note']==null?'':'\nNote: ${row['admin_note']}'}')));
    }
    final credit=row['transaction_type']=='credit';
    return Card(child:ListTile(leading:Icon(credit?Icons.south_west:Icons.north_east,color:credit?Colors.green:Colors.red),title:Text(row['description']?.toString()??'Wallet Transaction'),subtitle:Text(ist(row['created_at'])),trailing:Text('${credit?'+':'−'}${money(row['amount'])}',style:TextStyle(color:credit?Colors.green:Colors.red,fontWeight:FontWeight.w900))));
  }).toList();
 }
 String ist(dynamic raw){final d=DateTime.tryParse(raw?.toString()??'');if(d==null)return '—';final t=d.toLocal();return '${t.day.toString().padLeft(2,'0')}/${t.month.toString().padLeft(2,'0')}/${t.year} ${t.hour%12==0?12:t.hour%12}:${t.minute.toString().padLeft(2,'0')} ${t.hour>=12?'PM':'AM'}';}
 Future<void> load()async{if(mounted)setState(()=>loading=true);error=null;try{
  final w=await db.from('seller_wallets').select('balance,hold_balance').eq('seller_id',widget.sellerId).maybeSingle();balance=(w?['balance'] as num?)??0;holdBalance=(w?['hold_balance'] as num?)??0;
  transactions=w==null?[]:List<Map<String,dynamic>>.from(await db.from('seller_wallet_transactions').select('id,order_id,transaction_type,amount,description,created_at').eq('seller_id',widget.sellerId).order('created_at',ascending:false).limit(100));
  banks=List<Map<String,dynamic>>.from(await db.from('seller_wallet_bank_accounts').select('id,account_holder,bank_name,account_number,ifsc_code,created_at').eq('seller_id',widget.sellerId).order('created_at',ascending:false));
  withdrawals=List<Map<String,dynamic>>.from(await db.from('seller_wallet_withdrawals').select('id,amount,status,utr_reference,admin_note,created_at,bank:seller_wallet_bank_accounts!seller_wallet_withdrawals_bank_account_id_fkey(account_holder,bank_name,account_number,ifsc_code)').eq('seller_id',widget.sellerId).order('created_at',ascending:false).limit(50));
 }catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> addBank()async{final h=TextEditingController(),b=TextEditingController(),n=TextEditingController(),i=TextEditingController();try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Add Bank Account'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:h,decoration:const InputDecoration(labelText:'Account Holder Name')),TextField(controller:b,decoration:const InputDecoration(labelText:'Bank Name')),TextField(controller:n,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Account Number')),TextField(controller:i,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(labelText:'IFSC Code'))])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save Account'))]));
  if(ok!=true)return;final code=i.text.trim().toUpperCase();if(h.text.trim().isEmpty||b.text.trim().isEmpty||n.text.trim().length<6||!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(code))throw Exception('Enter valid bank details and IFSC code.');
  setState(()=>busy=true);await db.from('seller_wallet_bank_accounts').insert({'seller_id':widget.sellerId,'account_holder':h.text.trim(),'bank_name':b.text.trim(),'account_number':n.text.trim(),'ifsc_code':code});await load();
 }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Bank Account Save Failed: $e')));}finally{h.dispose();b.dispose();n.dispose();i.dispose();if(mounted)setState(()=>busy=false);}}
 Future<void> selectBankAndWithdraw()async{if(banks.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Add A Bank Account Before Requesting A Withdrawal.')));return;}Map<String,dynamic>? selected;if(banks.length==1){selected=banks.first;}else{selected=await showDialog<Map<String,dynamic>>(context:context,builder:(c)=>AlertDialog(title:const Text('Select Bank Account'),content:Column(mainAxisSize:MainAxisSize.min,children:banks.map((b)=>ListTile(leading:const Icon(Icons.account_balance),title:Text(b['bank_name'].toString()),subtitle:Text('****${b['account_number'].toString().substring(b['account_number'].toString().length-4)}'),onTap:()=>Navigator.pop(c,b))).toList(),)));}if(selected!=null)await withdraw(selected);}
 Future<void> withdraw(Map<String,dynamic> b)async{if(balance<=0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Withdrawal Is Available Only When Your Wallet Has Funds.')));return;}final a=TextEditingController();try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Withdraw To Bank'),content:TextField(controller:a,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Amount',prefixText:'₹ ')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Continue'))]));if(ok!=true)return;
  final v=double.tryParse(a.text.trim());if(v==null||!v.isFinite||v<=0)throw Exception('Enter a valid amount greater than zero.');if(v>balance)throw Exception('Withdrawal Amount Cannot Exceed Available Balance.');
  final suffix=b['account_number'].toString();final confirm=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Confirm Withdrawal'),content:Text('Request ${money(v)} to ${b['bank_name']} account ending ${suffix.substring(suffix.length-4)}? This amount will be reserved.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Confirm'))]));if(confirm!=true)return;
  setState(()=>busy=true);await db.rpc('request_seller_wallet_withdrawal',params:{'p_bank_account_id':b['id'],'p_amount':v});await load();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Withdrawal Request Submitted.')));
 }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Withdrawal Failed: $e')));}finally{a.dispose();if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Wallet'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('Wallet Could Not Load: $error'))):RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
  Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Available Wallet Balance'),
    Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
      Expanded(child:Text(money(balance),style:const TextStyle(fontSize:30,fontWeight:FontWeight.w900))),
      FilledButton.icon(onPressed:busy||balance<=0||banks.isEmpty?null:selectBankAndWithdraw,icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('Withdraw')),
    ]),
    Text('Hold Balance: ${money(holdBalance)}',style:const TextStyle(color:Colors.orange,fontWeight:FontWeight.w800)),
    const Text('Only Available Balance Can Be Withdrawn. Hold Balance Is Locked Until Settlement.'),
  ]))),
  const SizedBox(height:16),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Bank Accounts',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),OutlinedButton.icon(onPressed:busy?null:addBank,icon:const Icon(Icons.add),label:const Text('Add Bank'))]),
  if(banks.isEmpty)const Text('Add Your Bank Account To Request A Withdrawal.'),
  for(final b in banks)Card(child:ListTile(leading:const Icon(Icons.account_balance),title:Text(b['bank_name'].toString()),subtitle:Text('${b['account_holder']} • ****${b['account_number'].toString().substring(b['account_number'].toString().length-4)}\nIFSC: ${b['ifsc_code']}'),isThreeLine:true)),
  ..._combinedWalletHistory(),
])));
}
class AdminSellerWalletWithdrawalsPage extends StatefulWidget{const AdminSellerWalletWithdrawalsPage({super.key});@override State<AdminSellerWalletWithdrawalsPage> createState()=>_AdminSellerWalletWithdrawalsPageState();}
class _AdminSellerWalletWithdrawalsPageState extends State<AdminSellerWalletWithdrawalsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{if(mounted)setState(()=>loading=true);try{rows=List<Map<String,dynamic>>.from(await db.from('seller_wallet_withdrawals').select('id,seller_id,amount,status,created_at,bank:seller_wallet_bank_accounts!seller_wallet_withdrawals_bank_account_id_fkey(account_holder,bank_name,account_number,ifsc_code),seller:seller_profiles!seller_wallet_withdrawals_seller_id_fkey(store_name,seller_code,owner_name)').eq('status','pending').order('created_at'));error=null;}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> review(Map<String,dynamic> r,String status)async{final u=TextEditingController(),n=TextEditingController();try{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='paid'?'Confirm Bank Transfer':'Reject Withdrawal'),content:Column(mainAxisSize:MainAxisSize.min,children:[if(status=='paid')TextField(controller:u,decoration:const InputDecoration(labelText:'UTR / Bank Reference')),TextField(controller:n,decoration:const InputDecoration(labelText:'Admin Note / Rejection Reason'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='paid'?'Mark Paid':'Reject'))]));if(ok!=true)return;if(status=='paid'&&u.text.trim().isEmpty)throw Exception('UTR reference required after bank transfer.');setState(()=>busy=true);await db.rpc('admin_review_seller_wallet_withdrawal',params:{'p_withdrawal_id':r['id'],'p_status':status,'p_utr_reference':u.text.trim(),'p_admin_note':n.text.trim()});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Action Failed: $e')));}finally{u.dispose();n.dispose();if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Seller Wallet Withdrawals'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):rows.isEmpty?const Center(child:Text('No Pending Seller Withdrawals')):ListView(padding:const EdgeInsets.all(14),children:rows.map((r){final b=r['bank'] as Map? ?? {};final s=r['seller'] as Map? ?? {};return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Withdrawal • ₹${(r['amount'] as num).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),Text('Store: ${s['store_name']??'—'} • ${s['seller_code']??'—'}'),Text('Owner: ${s['owner_name']??'—'}'),Text('Account Holder: ${b['account_holder']??'—'}'),Text('Bank: ${b['bank_name']??'—'}'),Text('Account: ${b['account_number']??'—'}'),Text('IFSC: ${b['ifsc_code']??'—'}'),const SizedBox(height:10),Row(children:[Expanded(child:OutlinedButton(onPressed:busy?null:()=>review(r,'rejected'),child:const Text('Reject'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>review(r,'paid'),child:const Text('Mark Paid')))])])));}).toList()));}
class AdminCustomerWalletWithdrawalsPage extends StatefulWidget{const AdminCustomerWalletWithdrawalsPage({super.key});@override State<AdminCustomerWalletWithdrawalsPage> createState()=>_AdminCustomerWalletWithdrawalsPageState();}
class _AdminCustomerWalletWithdrawalsPageState extends State<AdminCustomerWalletWithdrawalsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{setState(()=>loading=true);try{rows=List<Map<String,dynamic>>.from(await db.from('customer_wallet_withdrawals').select('id,customer_id,amount,status,created_at,bank:customer_wallet_bank_accounts!customer_wallet_withdrawals_bank_account_id_fkey(account_holder,bank_name,account_number,ifsc_code),customer:profiles!customer_wallet_withdrawals_customer_id_fkey(full_name,phone,customer_code)').eq('status','pending').order('created_at'));error=null;}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> review(Map<String,dynamic> r,String status)async{final utr=TextEditingController(),note=TextEditingController();try{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='paid'?'Confirm Bank Transfer':'Reject Withdrawal'),content:status=='paid'?TextField(controller:utr,decoration:const InputDecoration(labelText:'UTR / Bank Reference')):TextField(controller:note,decoration:const InputDecoration(labelText:'Reason (Optional)')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='paid'?'Mark Paid':'Reject'))]));if(ok!=true)return;if(status=='paid'&&utr.text.trim().isEmpty)throw Exception('UTR reference required.');setState(()=>busy=true);await db.rpc('admin_review_customer_wallet_withdrawal',params:{'p_withdrawal_id':r['id'],'p_status':status,'p_utr_reference':utr.text.trim(),'p_admin_note':note.text.trim()});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Action Failed: $e')));}finally{utr.dispose();note.dispose();if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Wallet Withdrawals'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):rows.isEmpty?const Center(child:Text('No Pending Withdrawal Requests')):ListView(padding:const EdgeInsets.all(14),children:rows.map((r){final b=r['bank'] as Map? ?? {}; final customer=r['customer'] as Map? ?? {};return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Withdrawal • ₹${(r['amount'] as num).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),Text('Customer ID: ${customer['customer_code']??'—'}'),Text('Customer: ${customer['full_name']??r['customer_id']} • ${customer['phone']??''}'),Text('Account Holder: ${b['account_holder']??'—'}'),Text('Bank: ${b['bank_name']??'—'}'),Text('Account: ${b['account_number']??'—'}'),Text('IFSC: ${b['ifsc_code']??'—'}'),const SizedBox(height:10),Row(children:[Expanded(child:OutlinedButton(onPressed:busy?null:()=>review(r,'rejected'),child:const Text('Reject'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>review(r,'paid'),child:const Text('Mark Paid')))])])));}).toList()));
}
class AdminCustomerRefundsPage extends StatefulWidget{const AdminCustomerRefundsPage({super.key});@override State<AdminCustomerRefundsPage> createState()=>_AdminCustomerRefundsPageState();}
class _AdminCustomerRefundsPageState extends State<AdminCustomerRefundsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[],orderRefunds=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{setState(()=>loading=true);try{
  rows=List<Map<String,dynamic>>.from(await db.from('return_requests').select('id,order_id,customer_id,reason,status,order:orders!return_requests_order_id_fkey(subtotal,total_amount)').inFilter('status',['refund_pending','received']).order('created_at'));
  orderRefunds=List<Map<String,dynamic>>.from(await db.from('order_refund_requests').select('id,order_id,customer_id,reason,status,requested_amount,admin_note,created_at,reviewed_at').order('created_at',ascending:false).limit(150));
  error=null;
 }catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> reviewOrderRefund(Map<String,dynamic> r,String status)async{
  final note=TextEditingController();
  try{
   final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='approved'?'Approve And Refund Via Razorpay':'Reject Order Refund'),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${r['order_id'].toString().substring(0,8)}'),Text('Customer: ${r['customer_id']}'),Text('Refund Amount: ₹${((r['requested_amount'] as num?)??0).toStringAsFixed(2)}'),Text('Reason: ${r['reason']}'),TextField(controller:note,decoration:const InputDecoration(labelText:'Admin Note (Optional)'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='approved'?'Approve And Refund':'Reject'))]));
   if(ok!=true)return;setState(()=>busy=true);
   await db.rpc('admin_review_order_refund',params:{'p_refund_id':r['id'],'p_status':status,'p_note':note.text.trim()});
   if(status=='approved'){
    final response=await db.functions.invoke('razorpay-payments',body:{'order_refund_request_id':r['id']},headers:{'x-action':'create-refund'});
    if(response.status<200||response.status>=300)throw Exception('Razorpay Refund Could Not Be Started: ${response.data}');
   }
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(status=='approved'?'Razorpay Refund Initiated. Final Status Will Update After Gateway Confirmation.':'Refund Request Rejected')));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Review Failed: $e')));}finally{note.dispose();if(mounted)setState(()=>busy=false);}
 }
 Future<void> creditReturn(Map<String,dynamic> r)async{
  final o=r['order'] as Map? ?? {};final amt=TextEditingController(text:(o['total_amount']??o['subtotal']??'').toString());
  try{
   final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Refund Via Razorpay'),content:TextField(controller:amt,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Refund Amount',prefixText:'₹ ')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Start Razorpay Refund'))]));
   if(ok!=true)return;final v=double.tryParse(amt.text.trim());if(v==null||v<=0)throw Exception('Enter valid refund amount.');
   setState(()=>busy=true);
   final response=await db.functions.invoke('razorpay-payments',body:{'return_request_id':r['id'],'amount':v});
   if(response.status<200||response.status>=300)throw Exception('Razorpay Refund Could Not Be Started: ${response.data}');
   await load();
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Failed: $e')));}finally{amt.dispose();if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Customer Refunds'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):ListView(padding:const EdgeInsets.all(14),children:[
  const Text('Order Refund Ledger',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
  const Padding(padding:EdgeInsets.only(top:4,bottom:8),child:Text('Customer Refunds Are Returned Through Razorpay. Seller Settlement And Delivery Charges Are Tracked Separately.')),
  if(orderRefunds.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No Order Refund Requests')),
  for(final r in orderRefunds)Card(child:ExpansionTile(
    title:Text('Order #${r['order_id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),
    subtitle:Text('Status: ${r['status']} • Refund: ₹${((r['requested_amount'] as num?)??0).toStringAsFixed(2)}'),
    children:[Padding(padding:const EdgeInsets.fromLTRB(14,0,14,10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Customer: ${r['customer_id']}'),Text('Reason: ${r['reason']}'),
      if(r['admin_note']!=null)Text('Admin Note: ${r['admin_note']}'),
      _AdminRefundAccountingPanel(orderId:r['order_id'].toString(),customerId:r['customer_id'].toString()),
      if(r['status']=='received')Row(children:[
        Expanded(child:OutlinedButton(onPressed:busy?null:()=>reviewOrderRefund(r,'rejected'),child:const Text('Reject'))),
        const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>reviewOrderRefund(r,'approved'),child:const Text('Verify Return And Refund Via Razorpay'))),
      ]) else if(r['status']=='pending'||r['status']=='approved')const Text('Waiting For Shiprocket Reverse Pickup And Seller Receipt. No Refund Can Be Issued Yet.'),

    ]))],
  )),
  const SizedBox(height:18),const Text('Product Return Refunds',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
  if(rows.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No Pending Return Refunds')),
  for(final r in rows)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${r['order_id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),Text('Customer: ${r['customer_id']}'),Text('Reason: ${r['reason']}'),Text('Status: ${r['status']}'),const SizedBox(height:8),if(r['status']=='received')SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:()=>creditReturn(r),child:const Text('Verify Return And Refund Via Razorpay')))else const Text('Waiting For Shiprocket Reverse Pickup And Seller Receipt. Refund Is Locked.')]))),
 ]));
}

class _AdminRefundAccountingPanel extends StatefulWidget{
 const _AdminRefundAccountingPanel({required this.orderId,required this.customerId});
 final String orderId,customerId;
 @override State<_AdminRefundAccountingPanel> createState()=>_AdminRefundAccountingPanelState();
}
class _AdminRefundAccountingPanelState extends State<_AdminRefundAccountingPanel>{
 late Future<Map<String,dynamic>> future;
 @override void initState(){super.initState();future=_load();}
 Future<Map<String,dynamic>> _load()async{
  final db=Supabase.instance.client;
  final order=await db.from('orders').select('subtotal,delivery_fee,total_amount,delivery_quote').eq('id',widget.orderId).maybeSingle();
  final holds=List<Map<String,dynamic>>.from(await db.from('seller_wallet_holds').select('seller_id,gross_sale,delivery_charge,delivery_payer,status,release_at,shipment_id').eq('order_id',widget.orderId));
  final shipments=List<Map<String,dynamic>>.from(await db.from('shiprocket_shipments').select('id,seller_id,courier_name,current_status,delivery_charge,settlement_status,delivery_charge_source,delivery_charge_invoice_ref,delivered_at').eq('order_id',widget.orderId));
  final sellerLedger=List<Map<String,dynamic>>.from(await db.from('seller_wallet_transactions').select('seller_id,transaction_type,amount,description,reference_key,created_at,shipment_id').eq('order_id',widget.orderId).order('created_at'));
  final customerLedger=List<Map<String,dynamic>>.from(await db.from('customer_wallet_transactions').select('transaction_type,amount,description,reference_key,created_at').eq('order_id',widget.orderId).eq('customer_id',widget.customerId).order('created_at'));
  return {'order':order??{},'holds':holds,'shipments':shipments,'seller_ledger':sellerLedger,'customer_ledger':customerLedger};
 }
 String money(dynamic v)=>'₹${((v as num?)??0).toStringAsFixed(2)}';
 @override Widget build(BuildContext context)=>FutureBuilder<Map<String,dynamic>>(future:future,builder:(context,s){
  if(s.connectionState==ConnectionState.waiting)return const Padding(padding:EdgeInsets.all(12),child:LinearProgressIndicator());
  if(s.hasError)return Padding(padding:const EdgeInsets.all(8),child:Text('Accounting Details Unavailable: ${s.error}'));
  final d=s.data!,o=d['order'] as Map,holds=d['holds'] as List,shipments=d['shipments'] as List,sellerLedger=d['seller_ledger'] as List,customerLedger=d['customer_ledger'] as List;
  return Padding(padding:const EdgeInsets.only(top:10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   const Divider(),const Text('Customer Payment',style:TextStyle(fontWeight:FontWeight.w900)),
   Text('Product Subtotal: ${money(o['subtotal'])}'),Text('Delivery Fee Charged To Customer: ${money(o['delivery_fee'])}'),Text('Customer Order Total: ${money(o['total_amount'])}'),
   Text('Razorpay Refund History: ${customerLedger.length} legacy wallet transaction(s)'),
   for(final t in customerLedger)Text('• ${t['transaction_type']} ${money(t['amount'])} — ${t['description']??''}'),
   const Divider(),const Text('Seller Hold And Settlement',style:TextStyle(fontWeight:FontWeight.w900)),
   if(holds.isEmpty)const Text('No Seller Hold Record Found'),
   for(final h in holds)Padding(padding:const EdgeInsets.only(top:5),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Seller: ${h['seller_id']}'),Text('Product Sale Held: ${money(h['gross_sale'])}'),Text('Delivery Payer: ${(h['delivery_payer']??'—').toString().toUpperCase()}'),Text('Delivery Charge Estimate / Recorded: ${money(h['delivery_charge'])}'),Text('Hold Status: ${h['status']}'),Text('Release At: ${h['release_at']??'—'}'),
   ])),
   const Divider(),const Text('Delivery / Carrier Account',style:TextStyle(fontWeight:FontWeight.w900)),
   if(shipments.isEmpty)const Text('No Shipment Record Found'),
   for(final sh in shipments)Padding(padding:const EdgeInsets.only(top:5),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Courier: ${sh['courier_name']??'Not Assigned'} • ${sh['current_status']??'—'}'),Text('Carrier Charge Recorded: ${money(sh['delivery_charge'])}'),Text('Settlement: ${sh['settlement_status']??'—'}'),Text('Charge Source: ${sh['delivery_charge_source']??'—'}'),Text('Invoice Reference: ${sh['delivery_charge_invoice_ref']??'Not Verified'}'),
   ])),
   const Divider(),const Text('Seller Wallet Ledger',style:TextStyle(fontWeight:FontWeight.w900)),
   if(sellerLedger.isEmpty)const Text('No Seller Wallet Transactions Found'),
   for(final t in sellerLedger)Text('• Seller ${t['seller_id']} | ${t['transaction_type']} ${money(t['amount'])} | ${t['description']??''}'),
   const SizedBox(height:8),
   const Text('A Checkout Estimate Is Not A Final Carrier Invoice. Invoice Differences Must Be Verified Before Delivery Cost Is Marked Final.',style:TextStyle(fontSize:11,fontStyle:FontStyle.italic)),
  ]));
 });
}
class AdminOrderCancellationsPage extends StatefulWidget{const AdminOrderCancellationsPage({super.key});@override State<AdminOrderCancellationsPage> createState()=>_AdminOrderCancellationsPageState();}
class _AdminOrderCancellationsPageState extends State<AdminOrderCancellationsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{setState(()=>loading=true);try{rows=List<Map<String,dynamic>>.from(await db.from('customer_order_cancellation_requests').select('id,order_id,customer_id,reason,status,created_at,order:orders!customer_order_cancellation_requests_order_id_fkey(subtotal,delivery_fee,total_amount,payment_method,payment_status,status)').eq('status','pending').order('created_at'));error=null;}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> review(Map<String,dynamic> r,String status)async{
  final o=r['order'] as Map? ?? {};
  final method=(o['payment_method']??'').toString().toLowerCase();final paid=['paid','captured','completed','success'].contains((o['payment_status']??'').toString().toLowerCase())&&!method.contains('cod')&&!method.contains('cash on delivery');
  final amount=TextEditingController(text:paid?(o['total_amount']??o['subtotal']??0).toString():'0');final note=TextEditingController();
  try{
   final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='approved'?'Approve Cancellation':'Reject Cancellation'),content:Column(mainAxisSize:MainAxisSize.min,children:[Text('Order #${r['order_id'].toString().substring(0,8)}'),Text('Payment: ${o['payment_method']??'—'} • ${o['payment_status']??'—'}'),if(status=='approved'&&paid)Text('Refund To Original Payment Method: ₹${amount.text}'),TextField(controller:note,decoration:const InputDecoration(labelText:'Admin Note (Optional)'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='approved'?'Approve':'Reject'))]));
   if(ok!=true)return;
   final v=double.tryParse(amount.text.trim())??0;final maxRefund=(o['total_amount'] as num?)?.toDouble()??(((o['subtotal'] as num?)??0).toDouble()+((o['delivery_fee'] as num?)??0).toDouble());
   if(status=='approved'&&paid&&(v<=0||v>maxRefund))throw Exception('Refund amount must be greater than zero and no more than the order total.');
   setState(()=>busy=true);
   await db.rpc('admin_review_order_cancellation',params:{'p_request_id':r['id'],'p_status':status,'p_refund_amount':v,'p_admin_note':note.text.trim()});
   if(status=='approved'&&paid){
    final response=await db.functions.invoke('razorpay-payments',body:{'cancellation_request_id':r['id']},headers:{'x-action':'create-refund'});
    if(response.status<200||response.status>=300)throw Exception('Cancellation approved, but Razorpay Refund could not be started: ${response.data}');
   }
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(status=='approved'?(paid?'Cancellation Approved. Razorpay Refund Initiated.':'Order Cancelled'):'Cancellation Request Rejected')));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Action Failed: $e')));}finally{amount.dispose();note.dispose();if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Order Cancellations'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):rows.isEmpty?const Center(child:Text('No Pending Cancellation Requests')):ListView(padding:const EdgeInsets.all(14),children:rows.map((r){final o=r['order'] as Map? ?? {};return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${r['order_id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),Text('Customer ID: ${r['customer_id']}'),Text('Reason: ${r['reason']}'),Text('Order Status: ${o['status']??'—'}'),Text('Payment: ${o['payment_method']??'—'} / ${o['payment_status']??'—'}'),Text('Order Total: ₹${o['subtotal']??'—'}'),const SizedBox(height:8),Row(children:[Expanded(child:OutlinedButton(onPressed:busy?null:()=>review(r,'rejected'),child:const Text('Reject'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>review(r,'approved'),child:const Text('Approve')))])])));}).toList()));
}
).hasMatch(pin.text.trim())){setState(()=>error='Enter a valid 6-digit delivery PIN code.');return;}
    setState(() { loading=true; error=null; options=[]; summary=null; });
    try{
      final session=Supabase.instance.client.auth.currentSession;if(session==null)throw Exception('Sign in again to calculate delivery charges.');
      final response=await Supabase.instance.client.functions.invoke('shiprocket-rate-quote',body:{'action':'seller_product_quote','product_id':widget.productId,'delivery_pincode':pin.text.trim(),'payment_method':'razorpay','weight_kg':widget.weight,'length_cm':widget.length,'breadth_cm':widget.breadth,'height_cm':widget.height,'package_type':widget.packageType});
      final data=response.data is Map?Map<String,dynamic>.from(response.data as Map):<String,dynamic>{};
      if(response.status<200||response.status>=300||data['error']!=null)throw Exception(data['error']?.toString()??'Could not calculate delivery rates.');
      options=(data['couriers'] as List? ?? []).whereType<Map>().map((x)=>Map<String,dynamic>.from(x)).toList();
      summary=data;
      if(options.isEmpty)throw Exception('No delivery service is available for this PIN-code route.');
    }catch(e){error=e.toString();}
    finally{if(mounted)setState(()=>loading=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Delivery Charges & Services')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Live Delivery Rate Calculator',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    const SizedBox(height:6),const Text('Enter a destination PIN code to compare available courier services for this product. Rates are estimates and may change at booking.'),
    const SizedBox(height:14),TextField(controller:pin,keyboardType:TextInputType.number,maxLength:6,decoration:const InputDecoration(labelText:'Delivery PIN Code',border:OutlineInputBorder(),counterText:'')),
    const SizedBox(height:10),FilledButton.icon(onPressed:loading?null:calculate,icon:loading?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.calculate_outlined),label:Text(loading?'Calculating...':'Calculate Delivery Charges')),
    if(error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
    if(summary!=null)...[
      const SizedBox(height:18),Text('Available Services • ${options.length}',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
      Text('Pickup PIN: ${summary!['pickup_pincode']??'—'}  •  Destination PIN: ${summary!['delivery_pincode']??'—'}',style:Theme.of(context).textTheme.bodySmall),
      const SizedBox(height:8),
      for(final item in options)Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Expanded(child:Text(item['courier_name']?.toString()??'Delivery Service',style:const TextStyle(fontWeight:FontWeight.w900))),Text('₹${(item['rate'] as num? ?? 0).toStringAsFixed(2)}',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900))]),
        const SizedBox(height:5),Wrap(spacing:12,runSpacing:6,children:[
          Text('Estimated: ${item['etd']??'Not Provided'}'),
          Text('Mode: ${item['mode']??'Standard'}'),
          if(item['chargeable_weight']!=null)Text('Chargeable: ${item['chargeable_weight']} Kg'),
          if(item['rating']!=null)Text('Rating: ${item['rating']}'),
        ]),
        if(item['cod_charges']!=null)Text('COD Charge: ₹${item['cod_charges']}'),
        if(item['other_charges']!=null)Text('Other Charges: ₹${item['other_charges']}'),
      ]))),
    ],
    const SizedBox(height:8),const Text('Final freight may vary after pickup scan, chargeable-weight verification, COD selection and courier billing. Seller settlement uses the verified delivery invoice.',style:TextStyle(fontSize:11)),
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
  late final pickupName=TextEditingController(text:widget.seller['pickup_contact_name']?.toString()??widget.seller['owner_name']?.toString()??''),pickupPhone=TextEditingController(text:widget.seller['pickup_phone']?.toString()??''),pickupEmail=TextEditingController(text:widget.seller['pickup_email']?.toString()??''),pickupLine1=TextEditingController(text:widget.seller['pickup_address_line1']?.toString()??widget.seller['address']?.toString()??''),pickupLine2=TextEditingController(text:widget.seller['pickup_address_line2']?.toString()??''),pickupLandmark=TextEditingController(text:widget.seller['pickup_landmark']?.toString()??''),pickupCity=TextEditingController(text:widget.seller['pickup_city']?.toString()??widget.seller['district']?.toString()??''),pickupDistrict=TextEditingController(text:widget.seller['pickup_district']?.toString()??widget.seller['district']?.toString()??''),pickupState=TextEditingController(text:widget.seller['pickup_state']?.toString()??widget.seller['state']?.toString()??''),pickupPin=TextEditingController(text:widget.seller['pickup_pincode']?.toString()??'');
  XFile? logo; bool saving=false; final String deliveryPayer='seller';
  @override void dispose(){for(final c in [store,owner,state,district,address,pickupName,pickupPhone,pickupEmail,pickupLine1,pickupLine2,pickupLandmark,pickupCity,pickupDistrict,pickupState,pickupPin]){c.dispose();}super.dispose();}
  Future<void> pickLogo()async{final f=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:86,maxWidth:1200);if(f!=null&&mounted)setState(()=>logo=f);}
  Future<String?> uploadLogo()async{if(logo==null)return widget.seller['logo_url']?.toString();final user=db.auth.currentUser!;final path='${user.id}/seller-logo-${DateTime.now().microsecondsSinceEpoch}.jpg';await db.storage.from('product-images').upload(path,File(logo!.path),fileOptions:const FileOptions(contentType:'image/jpeg'));return db.storage.from('product-images').getPublicUrl(path);}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Store & Pickup Settings')),body:ListView(padding:const EdgeInsets.all(16),children:[
    const Text('Store Logo',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    Center(child:Column(children:[CircleAvatar(radius:48,backgroundImage:logo!=null?FileImage(File(logo!.path)):((widget.seller['logo_url']?.toString().isNotEmpty??false)?NetworkImage(widget.seller['logo_url'].toString()) as ImageProvider:null),child:logo==null&&(widget.seller['logo_url']==null)?const Icon(Icons.storefront,size:38):null),const SizedBox(height:8),OutlinedButton.icon(onPressed:pickLogo,icon:const Icon(Icons.upload_outlined),label:Text(logo==null?'Upload Store Logo':'Change Store Logo'))])),
    const SizedBox(height:18),const Text('Business Profile',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    Padding(padding:const EdgeInsets.only(top:12),child:Text('Seller ID: ${widget.seller['seller_code']??'Not Assigned'}',style:const TextStyle(fontWeight:FontWeight.w700))),
    for(final e in [('Store Name',store),('Owner Name',owner),('State',state),('District / City',district),('Business Address',address)])Padding(padding:const EdgeInsets.only(top:12),child:TextField(controller:e.$2,maxLines:e.$1=='Business Address'?3:1,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
    const SizedBox(height:22),const Text('Delivery Charge Payment',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    const ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.local_shipping_outlined),title:Text('Seller Pays'),subtitle:Text('Customers Get Free Delivery. Delivery Charges Are Deducted From Seller Settlement.')),
    const SizedBox(height:22),const Text('Delivery Pickup Address',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900)),
    const Text('The Delivery Partner Will Pick Up Parcels From This Address. Complete And Verify All Contact And Address Details.',style:TextStyle(fontSize:12)),
    for(final e in [('Pickup Contact Name',pickupName),('Pickup Mobile Number',pickupPhone),('Pickup Email',pickupEmail),('House / Street / Village',pickupLine1),('Area / Address Line 2',pickupLine2),('Landmark',pickupLandmark),('City',pickupCity),('District',pickupDistrict),('State',pickupState),('6-Digit PIN Code',pickupPin)])Padding(padding:const EdgeInsets.only(top:12),child:TextField(controller:e.$2,keyboardType:e.$1.contains('mobile')||e.$1.contains('PIN')?TextInputType.phone:TextInputType.text,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
    const SizedBox(height:10),Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(12)),child:Text('Delivery Pickup Location: ${widget.seller['shiprocket_pickup_location_name']??'Not Connected Yet'}\nVerification: ${widget.seller['pickup_address_verified']==true?'Verified':'Pending Delivery Verification'}',style:const TextStyle(fontSize:12))),
    const SizedBox(height:18),FilledButton(onPressed:saving?null:()async{
      if(store.text.trim().isEmpty||owner.text.trim().isEmpty)return;
      final anyPickup=[pickupName,pickupPhone,pickupEmail,pickupLine1,pickupLine2,pickupLandmark,pickupCity,pickupDistrict,pickupState,pickupPin].any((c)=>c.text.trim().isNotEmpty);
      if(anyPickup&&([pickupName,pickupPhone,pickupEmail,pickupLine1,pickupCity,pickupDistrict,pickupState,pickupPin].any((c)=>c.text.trim().isEmpty)||!RegExp(r'^[0-9]{6}$').hasMatch(pickupPin.text.trim())||!RegExp(r'^[6-9][0-9]{9}$').hasMatch(pickupPhone.text.trim())||!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(pickupEmail.text.trim()))){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Complete Pickup Contact, Valid Mobile And Email, Full Address, City, District, State And 6-Digit PIN.')));return;}
      setState(()=>saving=true);try{final logoUrl=await uploadLogo();await db.from('seller_profiles').update({'store_name':store.text.trim(),'owner_name':owner.text.trim(),'state':state.text.trim(),'district':district.text.trim(),'address':address.text.trim(),'logo_url':logoUrl,'pickup_contact_name':pickupName.text.trim(),'pickup_phone':pickupPhone.text.trim(),'pickup_email':pickupEmail.text.trim(),'pickup_address_line1':pickupLine1.text.trim(),'pickup_address_line2':pickupLine2.text.trim(),'pickup_landmark':pickupLandmark.text.trim(),'pickup_city':pickupCity.text.trim(),'pickup_district':pickupDistrict.text.trim(),'pickup_state':pickupState.text.trim(),'pickup_pincode':pickupPin.text.trim(),'pickup_address_verified':false,'delivery_charge_payer':deliveryPayer}).eq('id',widget.seller['id']);if(mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Store And Pickup Details Saved. Delivery Pickup Verification Is Still Required.')));Navigator.pop(context);}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Update Failed: $e')));}finally{if(mounted)setState(()=>saving=false);}
    },child:Text(saving?'Saving...':'Save Store & Pickup Details')),
  ]));
}

class SellerOrdersPage extends StatefulWidget {
  const SellerOrdersPage({super.key,required this.orders});
  final List<Map<String,dynamic>> orders;
  @override State<SellerOrdersPage> createState()=>_SellerOrdersPageState();
}
class _SellerOrdersPageState extends State<SellerOrdersPage>{
  @override Widget build(BuildContext context)=>Scaffold(
    appBar: AppBar(title: const Text('Orders')),
    body: widget.orders.isEmpty
        ? const Center(child: Text('No Customer Orders Yet'))
        : ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: widget.orders.length,
            itemBuilder: (context, i) {
              final f = widget.orders[i];
              final order = f['orders'] is Map ? f['orders'] as Map : <String,dynamic>{};
              final address = order['delivery_address'] is Map ? order['delivery_address'] as Map : <String,dynamic>{};
              final items = order['order_items'] is List ? order['order_items'] as List : [];
              final status = (f['status'] ?? 'Processing').toString();
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Order #${f['order_id'].toString().substring(0,8)}', style: const TextStyle(fontWeight: FontWeight.w900)),
                      for (final item in items)
                        Text('${(item['products'] as Map?)?['name'] ?? 'Product'} × ${item['quantity']}'),
                      Text('Deliver To: ${address['name'] ?? ''}, ${address['district'] ?? ''}, ${address['state'] ?? ''} • ${address['pincode'] ?? ''}'),
                      const SizedBox(height: 8),
                      Row(children: [
                        const Icon(Icons.local_shipping_outlined, size: 18),
                        const SizedBox(width: 6),
                        Expanded(child: Text('Delivery Status: ${status.toUpperCase()}')),
                        const Icon(Icons.lock_outline, size: 16),
                      ]),
                      const SizedBox(height: 4),
                      Text('Delivery Status Is Updated Automatically By The Delivery Service.', style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              );
            },
          ),
  );
}

class FarmAdminPage extends StatefulWidget {
  const FarmAdminPage({super.key});
  @override State<FarmAdminPage> createState()=>_FarmAdminPageState();
}

class _FarmAdminPageState extends State<FarmAdminPage> with SingleTickerProviderStateMixin {
  final db=Supabase.instance.client;
  final search=TextEditingController();
  late TabController tabs;
  late Future<List<dynamic>> future;
  @override void initState(){super.initState();tabs=TabController(length:10,vsync:this);refresh();}
  @override void dispose(){tabs.dispose();search.dispose();super.dispose();}
  void refresh(){future=_loadDashboard();}
  Future<List<dynamic>> _loadDashboard()async{
    try{await db.rpc('admin_cleanup_expired_seller_products');}catch(_){}
    return Future.wait([
    db.from('seller_profiles').select('id,user_id,store_name,owner_name,state,district,address,logo_url,verification_status,is_suspended,reapply_after,created_at,profiles!seller_profiles_user_id_fkey(full_name,phone),products(id,name,price,unit,status,image_paths,discount_percent,categories(name))').order('created_at',ascending:false),
    db.from('products').select('id,seller_id,name,description,price,unit,available_quantity,status,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name)').eq('status','pending_review').order('created_at',ascending:false),
    db.from('categories').select('*').order('sort_order'),
  ]);}
  Future<void> moderateSeller(Map<String,dynamic> seller,String status)async{
    try{await db.from('seller_profiles').update({'verification_status':status}).eq('id',seller['id']);if(mounted)setState(refresh);}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Seller update failed: $e')));}
  }
  Widget sellerCard(Map<String,dynamic> seller,{required bool application}){
    final ps=seller['products'] is List?seller['products'] as List:[];
    final categories=ps.map((p)=>(p is Map && p['categories'] is Map)?p['categories']['name']?.toString():null).whereType<String>().toSet().toList();
    final profile=seller['profiles'] is Map?seller['profiles'] as Map:<String,dynamic>{};
    final logo=seller['logo_url']?.toString()??'';
    return Card(margin:const EdgeInsets.only(bottom:10),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      ListTile(contentPadding:EdgeInsets.zero,leading:CircleAvatar(radius:26,backgroundImage:logo.isNotEmpty?NetworkImage(logo):null,child:logo.isEmpty?const Icon(Icons.storefront):null),title:Text(seller['store_name']?.toString()??'Store',style:const TextStyle(fontWeight:FontWeight.w900)),subtitle:Text('${seller['owner_name']??''} • ${profile['phone']??''} • ${seller['district']??''}, ${seller['state']??''}'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>AdminSellerDetailPage(seller:seller))).then((_)=>setState(refresh))),
      Wrap(spacing:6,runSpacing:6,children:categories.map((c)=>Chip(label:Text(c),visualDensity:VisualDensity.compact)).toList()),
      Text('${ps.length} products • ${seller['verification_status']} ${seller['is_suspended']==true?'• Removed':''}',style:Theme.of(context).textTheme.bodySmall),
      if(application)Row(children:[
        Expanded(child:FilledButton.icon(onPressed:()=>moderateSeller(seller,'approved'),icon:const Icon(Icons.check),label:const Text('Approve'))),
        const SizedBox(width:8),Expanded(child:OutlinedButton.icon(onPressed:()=>moderateSeller(seller,'rejected'),icon:const Icon(Icons.close),label:const Text('Reject'))),
      ]),
    ])));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Admin Moderation'),actions:[IconButton(onPressed:()=>setState(refresh),icon:const Icon(Icons.refresh))],bottom:TabBar(controller:tabs,isScrollable:true,tabAlignment:TabAlignment.start,padding:EdgeInsets.zero,labelPadding:const EdgeInsets.symmetric(horizontal:14),indicatorPadding:EdgeInsets.zero,tabs:const[
      Tab(text:'Applications'),Tab(text:'Approved'),Tab(text:'Rejected'),Tab(text:'Removed'),Tab(text:'Products'),Tab(text:'Categories'),Tab(text:'Auth Users'),Tab(text:'Refunds'),Tab(text:'Razorpay Events'),Tab(text:'Shiprocket Events'),
    ])),
    body:FutureBuilder<List<dynamic>>(future:future,builder:(context,snap){
      if(snap.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
      if(snap.hasError)return Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('Admin access unavailable: ${snap.error}')));
      final sellers=List<Map<String,dynamic>>.from(snap.data![0] as List);
      final products=List<Map<String,dynamic>>.from(snap.data![1] as List);
      final categories=List<Map<String,dynamic>>.from(snap.data![2] as List);
      return TabBarView(controller:tabs,children:[
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search seller applications',border:OutlineInputBorder()),onChanged:(_)=>setState((){})),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['verification_status']=='pending'&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:true)),
          if(sellers.where((s)=>s['verification_status']=='pending').isEmpty)const Center(child:Padding(padding:EdgeInsets.all(30),child:Text('No pending seller applications'))),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search approved sellers',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search.text=v)),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['verification_status']=='approved'&&s['is_suspended']!=true&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:false)),
          if(sellers.where((s)=>s['verification_status']=='approved'&&s['is_suspended']!=true).isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No approved sellers')),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search rejected sellers',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search.text=v)),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['verification_status']=='rejected'&&s['is_suspended']!=true&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:false)),
          if(sellers.where((s)=>s['verification_status']=='rejected'&&s['is_suspended']!=true).isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No rejected sellers')),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search removed sellers',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search.text=v)),
          const SizedBox(height:12),
          ...sellers.where((s)=>s['is_suspended']==true&&(s['store_name'].toString().toLowerCase().contains(search.text.toLowerCase())||s['owner_name'].toString().toLowerCase().contains(search.text.toLowerCase()))).map((s)=>sellerCard(s,application:false)),
          if(sellers.where((s)=>s['is_suspended']==true).isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No removed sellers')),
        ]),
        ListView(padding:const EdgeInsets.all(14),children:[
          const Text('Products awaiting approval',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
          if(products.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No pending products')),
          ...products.map((p){final images=p['image_paths'] is List?p['image_paths'] as List:[];final cat=(p['categories'] is Map)?p['categories']['name']?.toString():'Uncategorised';return Card(child:ListTile(
            leading:images.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.network(images.first.toString(),width:58,height:58,fit:BoxFit.cover)):const CircleAvatar(child:Icon(Icons.inventory_2)),
            title:Text(p['name'].toString()),subtitle:Text('${p['seller_profiles'] is Map?p['seller_profiles']['store_name']??'Seller':'Seller'} • $cat • ₹${p['price']} / ${p['unit']}'),
            trailing:Wrap(children:[
              IconButton(onPressed:()async{await db.from('products').update({'status':'active'}).eq('id',p['id']);if(mounted)setState(refresh);},icon:const Icon(Icons.check_circle,color:Colors.green)),
              IconButton(onPressed:()async{await db.from('products').update({'status':'rejected'}).eq('id',p['id']);if(mounted)setState(refresh);},icon:const Icon(Icons.cancel,color:Colors.red)),
            ]),
          ));}),
        ]),
        AdminCategoryManagerPage(categories:categories,onChanged:()=>setState(refresh)),
        const AdminAuthUsersPage(),
        const AdminCustomerRefundsPage(),
        ListView(padding:const EdgeInsets.all(14),children:[Card(child:ListTile(leading:const Icon(Icons.credit_card_outlined),title:const Text('Razorpay Events'),subtitle:const Text('Payments, refunds, settlements and webhook events'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const AdminRazorpayEventsPage()))))]),
        ListView(padding:const EdgeInsets.all(14),children:[Card(child:ListTile(leading:const Icon(Icons.local_shipping_outlined),title:const Text('Shiprocket Events'),subtitle:const Text('Shipment, tracking, NDR, reverse pickup and wallet events'),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const AdminShiprocketEventsPage()))))]),
      ]);
    }),
  );
}

class AdminCategoryManagerPage extends StatefulWidget {
  const AdminCategoryManagerPage({super.key,required this.categories,required this.onChanged});
  final List<Map<String,dynamic>> categories;final VoidCallback onChanged;
  @override State<AdminCategoryManagerPage> createState()=>_AdminCategoryManagerPageState();
}
class _AdminCategoryManagerPageState extends State<AdminCategoryManagerPage>{
  final db=Supabase.instance.client;
  Future<void> edit({Map<String,dynamic>? category})async{
    final name=TextEditingController(text:category?['name']?.toString()??'');
    final slug=TextEditingController(text:category?['slug']?.toString()??'');
    final order=TextEditingController(text:category?['sort_order']?.toString()??'0');
    XFile? image;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:Text(category==null?'Add category':'Edit category'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'Category name')),
        TextField(controller:slug,decoration:const InputDecoration(labelText:'Slug')),
        TextField(controller:order,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Sort order')),
        const SizedBox(height:10),
        OutlinedButton.icon(onPressed:()async{final x=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85,maxWidth:1200);if(x!=null)setDialog(()=>image=x);},icon:const Icon(Icons.upload),label:Text(image==null?'Upload category logo':'Change category logo')),
        if(image!=null)Image.file(File(image!.path),height:80),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))],
    )));
    if(ok!=true){name.dispose();slug.dispose();order.dispose();return;}
    try{
      var imageUrl=category?['image_url']?.toString();
      if(image!=null){final uid=db.auth.currentUser!.id;final path='$uid/category-${DateTime.now().microsecondsSinceEpoch}.jpg';await db.storage.from('product-images').upload(path,File(image!.path),fileOptions:const FileOptions(contentType:'image/jpeg'));imageUrl=db.storage.from('product-images').getPublicUrl(path);}
      final values={'name':name.text.trim(),'slug':slug.text.trim().isEmpty?name.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'),'-').replaceAll(RegExp(r'^-|-$'),''):slug.text.trim(),'sort_order':int.tryParse(order.text)??0,'image_url':imageUrl,'is_active':true};
      if(category==null)await db.from('categories').insert(values);else await db.from('categories').update(values).eq('id',category['id']);
      widget.onChanged();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Category save failed: $e')));}
    name.dispose();slug.dispose();order.dispose();
  }
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(14),children:[
    Row(children:[const Expanded(child:Text('Marketplace categories',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900))),FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add'))]),
    const SizedBox(height:10),
    ...widget.categories.map((c){final url=c['image_url']?.toString()??'';return Card(child:ListTile(
      leading:url.isNotEmpty?CircleAvatar(backgroundImage:NetworkImage(url)):const CircleAvatar(child:Icon(Icons.category)),
      title:Text(c['name'].toString()),subtitle:Text('Slug: ${c['slug']} • ${c['is_active']==true?'Active':'Hidden'}'),
      trailing:Wrap(children:[
        IconButton(onPressed:()=>edit(category:c),icon:const Icon(Icons.edit_outlined)),
        IconButton(onPressed:()async{final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delete category?'),content:Text('Remove ${c['name']} from the marketplace categories?'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))]));if(ok==true){try{await db.from('categories').delete().eq('id',c['id']);widget.onChanged();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Delete failed: $e')));}}},icon:const Icon(Icons.delete_outline,color:Colors.red)),
      ]),
    ));}),
  ]);
}

class AdminSellerDetailPage extends StatefulWidget {
  const AdminSellerDetailPage({super.key,required this.seller});
  final Map<String,dynamic> seller;
  @override State<AdminSellerDetailPage> createState()=>_AdminSellerDetailPageState();
}
class _AdminSellerDetailPageState extends State<AdminSellerDetailPage>{
  final db=Supabase.instance.client;
  String range='30 day';int orders=0;num sales=0;bool loading=true;List<Map<String,dynamic>> productRows=[];
  static const ranges=<String,int>{'Today':0,'7 day':7,'30 day':30,'6 Month':180,'12 Month':365};
  DateTime since(){final now=DateTime.now();return range=='Today'?DateTime(now.year,now.month,now.day):now.subtract(Duration(days:ranges[range]??30));}
  Future<void> load()async{setState(()=>loading=true);try{final r=await db.rpc('admin_get_seller_sales_summary',params:{'p_seller_id':widget.seller['id'],'p_since':since().toUtc().toIso8601String()});final row=r is List&&r.isNotEmpty?r.first as Map:{};if(mounted)setState(() { orders=(row['delivered_orders'] as num?)?.toInt()??0; sales=(row['gross_sales'] as num?)??0; loading=false; });}catch(e){if(mounted){setState(()=>loading=false);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Sales summary failed: $e')));}}}
  @override void initState(){super.initState();productRows=widget.seller['products'] is List?List<Map<String,dynamic>>.from(widget.seller['products']):[];load();}
  Future<void> editProduct(Map<String,dynamic> p)async{
    final name=TextEditingController(text:p['name']?.toString()??''),price=TextEditingController(text:p['price']?.toString()??''),stock=TextEditingController(text:p['available_quantity']?.toString()??'');
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Update product'),content:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(controller:name,decoration:const InputDecoration(labelText:'Product name')),
      TextField(controller:price,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Price')),
      TextField(controller:stock,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Available stock')),
    ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))]));
    if(ok==true){try{await db.from('products').update({'name':name.text.trim(),'price':num.parse(price.text),'available_quantity':num.parse(stock.text)}).eq('id',p['id']);if(mounted)setState((){final i=productRows.indexWhere((x)=>x['id']==p['id']);if(i>=0)productRows[i]={...productRows[i],'name':name.text.trim(),'price':num.parse(price.text),'available_quantity':num.parse(stock.text)};});}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Product update failed: $e')));}}
    name.dispose();price.dispose();stock.dispose();
  }
  Future<void> removeSeller()async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Remove seller for 30 days?'),content:const Text('Store products will be hidden immediately. Re-application is blocked for 30 days. Products linked to existing orders remain archived to protect order history.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Remove seller'))]));
    if(ok!=true)return;try{final until=await db.rpc('admin_remove_seller',params:{'p_seller_id':widget.seller['id']});if(mounted){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Seller removed. Reapply after ${until.toString()}')));Navigator.pop(context);}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Seller removal failed: $e')));}
  }
  @override Widget build(BuildContext context){
    final products=productRows;
    final logo=widget.seller['logo_url']?.toString()??'';
    final profile=widget.seller['profiles'] is Map?widget.seller['profiles'] as Map:<String,dynamic>{};
    return Scaffold(appBar:AppBar(title:const Text('Seller profile'),actions:[if(widget.seller['is_suspended']!=true)IconButton(onPressed:removeSeller,tooltip:'Remove seller',icon:const Icon(Icons.person_remove_alt_1,color:Colors.red))]),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        Card(child:ListTile(leading:CircleAvatar(radius:32,backgroundImage:logo.isNotEmpty?NetworkImage(logo):null,child:logo.isEmpty?const Icon(Icons.storefront):null),title:Text(widget.seller['store_name'].toString(),style:const TextStyle(fontWeight:FontWeight.w900)),subtitle:Text('${widget.seller['owner_name']} • ${profile['phone']??'No phone'} • ${widget.seller['district']}, ${widget.seller['state']}'))),
        Text('Seller status: ${widget.seller['is_suspended']==true?'Removed':'${widget.seller['verification_status']}'}'),
        const SizedBox(height:12),const Text('Sales & growth',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
        SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:ranges.keys.map((r)=>Padding(padding:const EdgeInsets.only(right:8),child:ChoiceChip(label:Text(r),selected:range==r,onSelected:(_){setState(()=>range=r);load();}))).toList())),
        Card(child:Padding(padding:const EdgeInsets.all(16),child:loading?const Center(child:CircularProgressIndicator()):Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('₹${sales.toStringAsFixed(2)}',style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),Text('$range gross sales')])),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('$orders',style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),const Text('Delivered orders')])),
        ]))),
        const SizedBox(height:12),const Text('Seller products',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
        if(products.isEmpty)const ListTile(title:Text('No products')),
        ...products.map((p){final imgs=p['image_paths'] is List?p['image_paths'] as List:[];final cat=p['categories'] is Map?p['categories']['name']?.toString()??'Uncategorised':'Uncategorised';return Card(child:Column(children:[
          ListTile(leading:imgs.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.network(imgs.first.toString(),width:60,height:60,fit:BoxFit.cover)):const CircleAvatar(child:Icon(Icons.inventory_2)),title:Text(p['name'].toString()),subtitle:Text('$cat • ₹${p['price']} / ${p['unit']} • ${p['status']}')),
          Padding(padding:const EdgeInsets.fromLTRB(12,0,12,12),child:Row(children:[
            TextButton.icon(onPressed:()=>editProduct(p),icon:const Icon(Icons.edit_outlined),label:const Text('Edit')),
            TextButton.icon(onPressed:()async{final v=TextEditingController(text:(p['discount_percent']??0).toString());final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Product discount'),content:TextField(controller:v,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(suffixText:'%')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save'))]));if(ok==true){try{final d=num.parse(v.text);if(d<0||d>90)throw Exception('Discount must be 0–90%.');await db.from('products').update({'discount_percent':d}).eq('id',p['id']);if(mounted)setState(()=>productRows=productRows.map((x)=>x['id']==p['id']?{...x,'discount_percent':d}:x).toList());}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Discount update failed: $e')));}}v.dispose();},icon:const Icon(Icons.local_offer_outlined),label:Text('${p['discount_percent']??0}%')),
            const Spacer(),IconButton(onPressed:()async{final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Delete product?'),content:Text('Remove ${p['name']} from the marketplace? If it has order history, it will be archived instead.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))]));if(ok!=true)return;try{final deleted=await db.rpc('admin_delete_product',params:{'p_product_id':p['id']});if(mounted){setState(()=>productRows=productRows.where((x)=>x['id']!=p['id']||deleted==false).map((x)=>x['id']==p['id']?{...x,'status':'archived'}:x).toList());ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(deleted==true?'Product deleted':'Product has order history; it was archived and hidden')));}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Product remove failed: $e')));}},icon:const Icon(Icons.delete_outline,color:Colors.red),tooltip:'Delete product'),
          ])),
        ]));}),
      ]));
  }
}


class AdminAuthUsersPage extends StatefulWidget {
  const AdminAuthUsersPage({super.key});
  @override State<AdminAuthUsersPage> createState()=>_AdminAuthUsersPageState();
}
class _AdminAuthUsersPageState extends State<AdminAuthUsersPage>{
  final db=Supabase.instance.client;
  final search=TextEditingController();
  bool loading=true;
  String? error;
  List<Map<String,dynamic>> users=[];
  @override void initState(){super.initState();load();}
  @override void dispose(){search.dispose();super.dispose();}
  Future<void> load()async{
    setState(()=>loading=true);error=null;
    try{
      final response=await db.functions.invoke('admin-auth-users',body:{'action':'list'});
      if(response.status<200||response.status>=300)throw Exception(response.data?['error']??'Unable to load Auth Users');
      final data=response.data;
      users=List<Map<String,dynamic>>.from(data is Map&&data['users'] is List?data['users']:[]);
    }catch(e){error=e.toString();}
    if(mounted)setState(()=>loading=false);
  }
  @override Widget build(BuildContext context){
    final q=search.text.trim().toLowerCase();
    final filtered=users.where((u)=>(u['email']??'').toString().toLowerCase().contains(q)||(u['phone']??'').toString().toLowerCase().contains(q)||(u['full_name']??'').toString().toLowerCase().contains(q)).toList();
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(14,14,14,8),child:Row(children:[
        Expanded(child:TextField(controller:search,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search email, name or phone',border:OutlineInputBorder()),onChanged:(_)=>setState((){}))),
        const SizedBox(width:8),IconButton(onPressed:load,icon:const Icon(Icons.refresh)),
      ])),
      Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:4),child:Align(alignment:Alignment.centerLeft,child:Text('${users.length} Auth users',style:Theme.of(context).textTheme.titleSmall))),
      Expanded(child:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('Auth Users unavailable: $error',textAlign:TextAlign.center))):filtered.isEmpty?const Center(child:Text('No matching users')):ListView.builder(padding:const EdgeInsets.all(12),itemCount:filtered.length,itemBuilder:(context,i){
        final u=filtered[i];final email=(u['email']??'').toString();final name=(u['full_name']??'').toString();final providers=u['providers'] is List?(u['providers'] as List).join(', '):'Email';
        final created=u['created_at']==null?'—':DateTime.tryParse(u['created_at'].toString())?.toLocal().toString().split('.').first??'—';
        final display=name.isNotEmpty?name:email;
        return Card(child:ListTile(
          leading:CircleAvatar(child:Text(display.isNotEmpty?display[0].toUpperCase():'U')),
          title:Text(display,style:const TextStyle(fontWeight:FontWeight.w800)),
          subtitle:Text('$email\n${u['phone']??'No phone'} • $providers\nJoined: $created',maxLines:3,overflow:TextOverflow.ellipsis),
          isThreeLine:true,
          trailing:Icon(u['banned_until']==null?Icons.verified_user_outlined:Icons.block,color:u['banned_until']==null?Colors.green:Colors.red),
        ));
      })),
    ]);
  }
}


class SellerWalletPage extends StatefulWidget {
 const SellerWalletPage({super.key,required this.sellerId}); final String sellerId;
 @override State<SellerWalletPage> createState()=>_SellerWalletPageState();
}
class _SellerWalletPageState extends State<SellerWalletPage>{
 final db=Supabase.instance.client; bool loading=true,busy=false; String? error;
 num balance=0,holdBalance=0; List<Map<String,dynamic>> transactions=[],banks=[],withdrawals=[];
 @override void initState(){super.initState();load();}
 String money(dynamic v)=>'₹${(v as num? ?? 0).toStringAsFixed(2)}';
 List<Widget> _combinedWalletHistory(){
  final entries=<Map<String,dynamic>>[
    ...withdrawals.map((w)=>{'kind':'withdrawal','row':w,'time':DateTime.tryParse(w['created_at']?.toString()??'')}),
    ...transactions.map((tx)=>{'kind':'transaction','row':tx,'time':DateTime.tryParse(tx['created_at']?.toString()??'')}),
  ]..sort((a,b)=>((b['time'] as DateTime?)??DateTime.fromMillisecondsSinceEpoch(0)).compareTo((a['time'] as DateTime?)??DateTime.fromMillisecondsSinceEpoch(0)));
  return entries.map((entry){
    final row=entry['row'] as Map<String,dynamic>;
    if(entry['kind']=='withdrawal'){
      final status=(row['status']??'pending').toString();
      final color=status=='paid'?Colors.green:status=='rejected'?Colors.red:Colors.orange;
      return Card(child:ListTile(leading:Icon(status=='paid'?Icons.check_circle:status=='rejected'?Icons.cancel:Icons.hourglass_top,color:color),title:Text('Withdrawal • ${money(row['amount'])} • ${status.toUpperCase()}'),subtitle:Text('${ist(row['created_at'])}${row['utr_reference']==null?'':'\nUTR: ${row['utr_reference']}'}${row['admin_note']==null?'':'\nNote: ${row['admin_note']}'}')));
    }
    final credit=row['transaction_type']=='credit';
    return Card(child:ListTile(leading:Icon(credit?Icons.south_west:Icons.north_east,color:credit?Colors.green:Colors.red),title:Text(row['description']?.toString()??'Wallet Transaction'),subtitle:Text(ist(row['created_at'])),trailing:Text('${credit?'+':'−'}${money(row['amount'])}',style:TextStyle(color:credit?Colors.green:Colors.red,fontWeight:FontWeight.w900))));
  }).toList();
 }
 String ist(dynamic raw){final d=DateTime.tryParse(raw?.toString()??'');if(d==null)return '—';final t=d.toLocal();return '${t.day.toString().padLeft(2,'0')}/${t.month.toString().padLeft(2,'0')}/${t.year} ${t.hour%12==0?12:t.hour%12}:${t.minute.toString().padLeft(2,'0')} ${t.hour>=12?'PM':'AM'}';}
 Future<void> load()async{if(mounted)setState(()=>loading=true);error=null;try{
  final w=await db.from('seller_wallets').select('balance,hold_balance').eq('seller_id',widget.sellerId).maybeSingle();balance=(w?['balance'] as num?)??0;holdBalance=(w?['hold_balance'] as num?)??0;
  transactions=w==null?[]:List<Map<String,dynamic>>.from(await db.from('seller_wallet_transactions').select('id,order_id,transaction_type,amount,description,created_at').eq('seller_id',widget.sellerId).order('created_at',ascending:false).limit(100));
  banks=List<Map<String,dynamic>>.from(await db.from('seller_wallet_bank_accounts').select('id,account_holder,bank_name,account_number,ifsc_code,created_at').eq('seller_id',widget.sellerId).order('created_at',ascending:false));
  withdrawals=List<Map<String,dynamic>>.from(await db.from('seller_wallet_withdrawals').select('id,amount,status,utr_reference,admin_note,created_at,bank:seller_wallet_bank_accounts!seller_wallet_withdrawals_bank_account_id_fkey(account_holder,bank_name,account_number,ifsc_code)').eq('seller_id',widget.sellerId).order('created_at',ascending:false).limit(50));
 }catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> addBank()async{final h=TextEditingController(),b=TextEditingController(),n=TextEditingController(),i=TextEditingController();try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Add Bank Account'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:h,decoration:const InputDecoration(labelText:'Account Holder Name')),TextField(controller:b,decoration:const InputDecoration(labelText:'Bank Name')),TextField(controller:n,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Account Number')),TextField(controller:i,textCapitalization:TextCapitalization.characters,decoration:const InputDecoration(labelText:'IFSC Code'))])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Save Account'))]));
  if(ok!=true)return;final code=i.text.trim().toUpperCase();if(h.text.trim().isEmpty||b.text.trim().isEmpty||n.text.trim().length<6||!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(code))throw Exception('Enter valid bank details and IFSC code.');
  setState(()=>busy=true);await db.from('seller_wallet_bank_accounts').insert({'seller_id':widget.sellerId,'account_holder':h.text.trim(),'bank_name':b.text.trim(),'account_number':n.text.trim(),'ifsc_code':code});await load();
 }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Bank Account Save Failed: $e')));}finally{h.dispose();b.dispose();n.dispose();i.dispose();if(mounted)setState(()=>busy=false);}}
 Future<void> selectBankAndWithdraw()async{if(banks.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Add A Bank Account Before Requesting A Withdrawal.')));return;}Map<String,dynamic>? selected;if(banks.length==1){selected=banks.first;}else{selected=await showDialog<Map<String,dynamic>>(context:context,builder:(c)=>AlertDialog(title:const Text('Select Bank Account'),content:Column(mainAxisSize:MainAxisSize.min,children:banks.map((b)=>ListTile(leading:const Icon(Icons.account_balance),title:Text(b['bank_name'].toString()),subtitle:Text('****${b['account_number'].toString().substring(b['account_number'].toString().length-4)}'),onTap:()=>Navigator.pop(c,b))).toList(),)));}if(selected!=null)await withdraw(selected);}
 Future<void> withdraw(Map<String,dynamic> b)async{if(balance<=0){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Withdrawal Is Available Only When Your Wallet Has Funds.')));return;}final a=TextEditingController();try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Withdraw To Bank'),content:TextField(controller:a,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Amount',prefixText:'₹ ')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Continue'))]));if(ok!=true)return;
  final v=double.tryParse(a.text.trim());if(v==null||!v.isFinite||v<=0)throw Exception('Enter a valid amount greater than zero.');if(v>balance)throw Exception('Withdrawal Amount Cannot Exceed Available Balance.');
  final suffix=b['account_number'].toString();final confirm=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Confirm Withdrawal'),content:Text('Request ${money(v)} to ${b['bank_name']} account ending ${suffix.substring(suffix.length-4)}? This amount will be reserved.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Confirm'))]));if(confirm!=true)return;
  setState(()=>busy=true);await db.rpc('request_seller_wallet_withdrawal',params:{'p_bank_account_id':b['id'],'p_amount':v});await load();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Withdrawal Request Submitted.')));
 }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Withdrawal Failed: $e')));}finally{a.dispose();if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Wallet'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Padding(padding:const EdgeInsets.all(20),child:Text('Wallet Could Not Load: $error'))):RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
  Card(child:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Available Wallet Balance'),
    Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
      Expanded(child:Text(money(balance),style:const TextStyle(fontSize:30,fontWeight:FontWeight.w900))),
      FilledButton.icon(onPressed:busy||balance<=0||banks.isEmpty?null:selectBankAndWithdraw,icon:const Icon(Icons.account_balance_wallet_outlined),label:const Text('Withdraw')),
    ]),
    Text('Hold Balance: ${money(holdBalance)}',style:const TextStyle(color:Colors.orange,fontWeight:FontWeight.w800)),
    const Text('Only Available Balance Can Be Withdrawn. Hold Balance Is Locked Until Settlement.'),
  ]))),
  const SizedBox(height:16),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Bank Accounts',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),OutlinedButton.icon(onPressed:busy?null:addBank,icon:const Icon(Icons.add),label:const Text('Add Bank'))]),
  if(banks.isEmpty)const Text('Add Your Bank Account To Request A Withdrawal.'),
  for(final b in banks)Card(child:ListTile(leading:const Icon(Icons.account_balance),title:Text(b['bank_name'].toString()),subtitle:Text('${b['account_holder']} • ****${b['account_number'].toString().substring(b['account_number'].toString().length-4)}\nIFSC: ${b['ifsc_code']}'),isThreeLine:true)),
  ..._combinedWalletHistory(),
])));
}
class AdminSellerWalletWithdrawalsPage extends StatefulWidget{const AdminSellerWalletWithdrawalsPage({super.key});@override State<AdminSellerWalletWithdrawalsPage> createState()=>_AdminSellerWalletWithdrawalsPageState();}
class _AdminSellerWalletWithdrawalsPageState extends State<AdminSellerWalletWithdrawalsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{if(mounted)setState(()=>loading=true);try{rows=List<Map<String,dynamic>>.from(await db.from('seller_wallet_withdrawals').select('id,seller_id,amount,status,created_at,bank:seller_wallet_bank_accounts!seller_wallet_withdrawals_bank_account_id_fkey(account_holder,bank_name,account_number,ifsc_code),seller:seller_profiles!seller_wallet_withdrawals_seller_id_fkey(store_name,seller_code,owner_name)').eq('status','pending').order('created_at'));error=null;}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> review(Map<String,dynamic> r,String status)async{final u=TextEditingController(),n=TextEditingController();try{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='paid'?'Confirm Bank Transfer':'Reject Withdrawal'),content:Column(mainAxisSize:MainAxisSize.min,children:[if(status=='paid')TextField(controller:u,decoration:const InputDecoration(labelText:'UTR / Bank Reference')),TextField(controller:n,decoration:const InputDecoration(labelText:'Admin Note / Rejection Reason'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='paid'?'Mark Paid':'Reject'))]));if(ok!=true)return;if(status=='paid'&&u.text.trim().isEmpty)throw Exception('UTR reference required after bank transfer.');setState(()=>busy=true);await db.rpc('admin_review_seller_wallet_withdrawal',params:{'p_withdrawal_id':r['id'],'p_status':status,'p_utr_reference':u.text.trim(),'p_admin_note':n.text.trim()});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Action Failed: $e')));}finally{u.dispose();n.dispose();if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Seller Wallet Withdrawals'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):rows.isEmpty?const Center(child:Text('No Pending Seller Withdrawals')):ListView(padding:const EdgeInsets.all(14),children:rows.map((r){final b=r['bank'] as Map? ?? {};final s=r['seller'] as Map? ?? {};return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Withdrawal • ₹${(r['amount'] as num).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),Text('Store: ${s['store_name']??'—'} • ${s['seller_code']??'—'}'),Text('Owner: ${s['owner_name']??'—'}'),Text('Account Holder: ${b['account_holder']??'—'}'),Text('Bank: ${b['bank_name']??'—'}'),Text('Account: ${b['account_number']??'—'}'),Text('IFSC: ${b['ifsc_code']??'—'}'),const SizedBox(height:10),Row(children:[Expanded(child:OutlinedButton(onPressed:busy?null:()=>review(r,'rejected'),child:const Text('Reject'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>review(r,'paid'),child:const Text('Mark Paid')))])])));}).toList()));}
class AdminCustomerWalletWithdrawalsPage extends StatefulWidget{const AdminCustomerWalletWithdrawalsPage({super.key});@override State<AdminCustomerWalletWithdrawalsPage> createState()=>_AdminCustomerWalletWithdrawalsPageState();}
class _AdminCustomerWalletWithdrawalsPageState extends State<AdminCustomerWalletWithdrawalsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{setState(()=>loading=true);try{rows=List<Map<String,dynamic>>.from(await db.from('customer_wallet_withdrawals').select('id,customer_id,amount,status,created_at,bank:customer_wallet_bank_accounts!customer_wallet_withdrawals_bank_account_id_fkey(account_holder,bank_name,account_number,ifsc_code),customer:profiles!customer_wallet_withdrawals_customer_id_fkey(full_name,phone,customer_code)').eq('status','pending').order('created_at'));error=null;}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> review(Map<String,dynamic> r,String status)async{final utr=TextEditingController(),note=TextEditingController();try{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='paid'?'Confirm Bank Transfer':'Reject Withdrawal'),content:status=='paid'?TextField(controller:utr,decoration:const InputDecoration(labelText:'UTR / Bank Reference')):TextField(controller:note,decoration:const InputDecoration(labelText:'Reason (Optional)')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='paid'?'Mark Paid':'Reject'))]));if(ok!=true)return;if(status=='paid'&&utr.text.trim().isEmpty)throw Exception('UTR reference required.');setState(()=>busy=true);await db.rpc('admin_review_customer_wallet_withdrawal',params:{'p_withdrawal_id':r['id'],'p_status':status,'p_utr_reference':utr.text.trim(),'p_admin_note':note.text.trim()});await load();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Action Failed: $e')));}finally{utr.dispose();note.dispose();if(mounted)setState(()=>busy=false);}}
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Wallet Withdrawals'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):rows.isEmpty?const Center(child:Text('No Pending Withdrawal Requests')):ListView(padding:const EdgeInsets.all(14),children:rows.map((r){final b=r['bank'] as Map? ?? {}; final customer=r['customer'] as Map? ?? {};return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Withdrawal • ₹${(r['amount'] as num).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17)),Text('Customer ID: ${customer['customer_code']??'—'}'),Text('Customer: ${customer['full_name']??r['customer_id']} • ${customer['phone']??''}'),Text('Account Holder: ${b['account_holder']??'—'}'),Text('Bank: ${b['bank_name']??'—'}'),Text('Account: ${b['account_number']??'—'}'),Text('IFSC: ${b['ifsc_code']??'—'}'),const SizedBox(height:10),Row(children:[Expanded(child:OutlinedButton(onPressed:busy?null:()=>review(r,'rejected'),child:const Text('Reject'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>review(r,'paid'),child:const Text('Mark Paid')))])])));}).toList()));
}
class AdminCustomerRefundsPage extends StatefulWidget{const AdminCustomerRefundsPage({super.key});@override State<AdminCustomerRefundsPage> createState()=>_AdminCustomerRefundsPageState();}
class _AdminCustomerRefundsPageState extends State<AdminCustomerRefundsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[],orderRefunds=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{setState(()=>loading=true);try{
  rows=List<Map<String,dynamic>>.from(await db.from('return_requests').select('id,order_id,customer_id,reason,status,order:orders!return_requests_order_id_fkey(subtotal,total_amount)').inFilter('status',['refund_pending','received']).order('created_at'));
  orderRefunds=List<Map<String,dynamic>>.from(await db.from('order_refund_requests').select('id,order_id,customer_id,reason,status,requested_amount,admin_note,created_at,reviewed_at').order('created_at',ascending:false).limit(150));
  error=null;
 }catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> reviewOrderRefund(Map<String,dynamic> r,String status)async{
  final note=TextEditingController();
  try{
   final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='approved'?'Approve And Refund Via Razorpay':'Reject Order Refund'),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${r['order_id'].toString().substring(0,8)}'),Text('Customer: ${r['customer_id']}'),Text('Refund Amount: ₹${((r['requested_amount'] as num?)??0).toStringAsFixed(2)}'),Text('Reason: ${r['reason']}'),TextField(controller:note,decoration:const InputDecoration(labelText:'Admin Note (Optional)'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='approved'?'Approve And Refund':'Reject'))]));
   if(ok!=true)return;setState(()=>busy=true);
   await db.rpc('admin_review_order_refund',params:{'p_refund_id':r['id'],'p_status':status,'p_note':note.text.trim()});
   if(status=='approved'){
    final response=await db.functions.invoke('razorpay-payments',body:{'order_refund_request_id':r['id']},headers:{'x-action':'create-refund'});
    if(response.status<200||response.status>=300)throw Exception('Razorpay Refund Could Not Be Started: ${response.data}');
   }
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(status=='approved'?'Razorpay Refund Initiated. Final Status Will Update After Gateway Confirmation.':'Refund Request Rejected')));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Review Failed: $e')));}finally{note.dispose();if(mounted)setState(()=>busy=false);}
 }
 Future<void> creditReturn(Map<String,dynamic> r)async{
  final o=r['order'] as Map? ?? {};final amt=TextEditingController(text:(o['total_amount']??o['subtotal']??'').toString());
  try{
   final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Refund Via Razorpay'),content:TextField(controller:amt,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Refund Amount',prefixText:'₹ ')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Start Razorpay Refund'))]));
   if(ok!=true)return;final v=double.tryParse(amt.text.trim());if(v==null||v<=0)throw Exception('Enter valid refund amount.');
   setState(()=>busy=true);
   final response=await db.functions.invoke('razorpay-payments',body:{'return_request_id':r['id'],'amount':v});
   if(response.status<200||response.status>=300)throw Exception('Razorpay Refund Could Not Be Started: ${response.data}');
   await load();
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Failed: $e')));}finally{amt.dispose();if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Customer Refunds'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):ListView(padding:const EdgeInsets.all(14),children:[
  const Text('Order Refund Ledger',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
  const Padding(padding:EdgeInsets.only(top:4,bottom:8),child:Text('Customer Refunds Are Returned Through Razorpay. Seller Settlement And Delivery Charges Are Tracked Separately.')),
  if(orderRefunds.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No Order Refund Requests')),
  for(final r in orderRefunds)Card(child:ExpansionTile(
    title:Text('Order #${r['order_id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),
    subtitle:Text('Status: ${r['status']} • Refund: ₹${((r['requested_amount'] as num?)??0).toStringAsFixed(2)}'),
    children:[Padding(padding:const EdgeInsets.fromLTRB(14,0,14,10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Customer: ${r['customer_id']}'),Text('Reason: ${r['reason']}'),
      if(r['admin_note']!=null)Text('Admin Note: ${r['admin_note']}'),
      _AdminRefundAccountingPanel(orderId:r['order_id'].toString(),customerId:r['customer_id'].toString()),
      if(r['status']=='received')Row(children:[
        Expanded(child:OutlinedButton(onPressed:busy?null:()=>reviewOrderRefund(r,'rejected'),child:const Text('Reject'))),
        const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>reviewOrderRefund(r,'approved'),child:const Text('Verify Return And Refund Via Razorpay'))),
      ]) else if(r['status']=='pending'||r['status']=='approved')const Text('Waiting For Shiprocket Reverse Pickup And Seller Receipt. No Refund Can Be Issued Yet.'),

    ]))],
  )),
  const SizedBox(height:18),const Text('Product Return Refunds',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
  if(rows.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No Pending Return Refunds')),
  for(final r in rows)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${r['order_id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),Text('Customer: ${r['customer_id']}'),Text('Reason: ${r['reason']}'),Text('Status: ${r['status']}'),const SizedBox(height:8),if(r['status']=='received')SizedBox(width:double.infinity,child:FilledButton(onPressed:busy?null:()=>creditReturn(r),child:const Text('Verify Return And Refund Via Razorpay')))else const Text('Waiting For Shiprocket Reverse Pickup And Seller Receipt. Refund Is Locked.')]))),
 ]));
}

class _AdminRefundAccountingPanel extends StatefulWidget{
 const _AdminRefundAccountingPanel({required this.orderId,required this.customerId});
 final String orderId,customerId;
 @override State<_AdminRefundAccountingPanel> createState()=>_AdminRefundAccountingPanelState();
}
class _AdminRefundAccountingPanelState extends State<_AdminRefundAccountingPanel>{
 late Future<Map<String,dynamic>> future;
 @override void initState(){super.initState();future=_load();}
 Future<Map<String,dynamic>> _load()async{
  final db=Supabase.instance.client;
  final order=await db.from('orders').select('subtotal,delivery_fee,total_amount,delivery_quote').eq('id',widget.orderId).maybeSingle();
  final holds=List<Map<String,dynamic>>.from(await db.from('seller_wallet_holds').select('seller_id,gross_sale,delivery_charge,delivery_payer,status,release_at,shipment_id').eq('order_id',widget.orderId));
  final shipments=List<Map<String,dynamic>>.from(await db.from('shiprocket_shipments').select('id,seller_id,courier_name,current_status,delivery_charge,settlement_status,delivery_charge_source,delivery_charge_invoice_ref,delivered_at').eq('order_id',widget.orderId));
  final sellerLedger=List<Map<String,dynamic>>.from(await db.from('seller_wallet_transactions').select('seller_id,transaction_type,amount,description,reference_key,created_at,shipment_id').eq('order_id',widget.orderId).order('created_at'));
  final customerLedger=List<Map<String,dynamic>>.from(await db.from('customer_wallet_transactions').select('transaction_type,amount,description,reference_key,created_at').eq('order_id',widget.orderId).eq('customer_id',widget.customerId).order('created_at'));
  return {'order':order??{},'holds':holds,'shipments':shipments,'seller_ledger':sellerLedger,'customer_ledger':customerLedger};
 }
 String money(dynamic v)=>'₹${((v as num?)??0).toStringAsFixed(2)}';
 @override Widget build(BuildContext context)=>FutureBuilder<Map<String,dynamic>>(future:future,builder:(context,s){
  if(s.connectionState==ConnectionState.waiting)return const Padding(padding:EdgeInsets.all(12),child:LinearProgressIndicator());
  if(s.hasError)return Padding(padding:const EdgeInsets.all(8),child:Text('Accounting Details Unavailable: ${s.error}'));
  final d=s.data!,o=d['order'] as Map,holds=d['holds'] as List,shipments=d['shipments'] as List,sellerLedger=d['seller_ledger'] as List,customerLedger=d['customer_ledger'] as List;
  return Padding(padding:const EdgeInsets.only(top:10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
   const Divider(),const Text('Customer Payment',style:TextStyle(fontWeight:FontWeight.w900)),
   Text('Product Subtotal: ${money(o['subtotal'])}'),Text('Delivery Fee Charged To Customer: ${money(o['delivery_fee'])}'),Text('Customer Order Total: ${money(o['total_amount'])}'),
   Text('Razorpay Refund History: ${customerLedger.length} legacy wallet transaction(s)'),
   for(final t in customerLedger)Text('• ${t['transaction_type']} ${money(t['amount'])} — ${t['description']??''}'),
   const Divider(),const Text('Seller Hold And Settlement',style:TextStyle(fontWeight:FontWeight.w900)),
   if(holds.isEmpty)const Text('No Seller Hold Record Found'),
   for(final h in holds)Padding(padding:const EdgeInsets.only(top:5),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Seller: ${h['seller_id']}'),Text('Product Sale Held: ${money(h['gross_sale'])}'),Text('Delivery Payer: ${(h['delivery_payer']??'—').toString().toUpperCase()}'),Text('Delivery Charge Estimate / Recorded: ${money(h['delivery_charge'])}'),Text('Hold Status: ${h['status']}'),Text('Release At: ${h['release_at']??'—'}'),
   ])),
   const Divider(),const Text('Delivery / Carrier Account',style:TextStyle(fontWeight:FontWeight.w900)),
   if(shipments.isEmpty)const Text('No Shipment Record Found'),
   for(final sh in shipments)Padding(padding:const EdgeInsets.only(top:5),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text('Courier: ${sh['courier_name']??'Not Assigned'} • ${sh['current_status']??'—'}'),Text('Carrier Charge Recorded: ${money(sh['delivery_charge'])}'),Text('Settlement: ${sh['settlement_status']??'—'}'),Text('Charge Source: ${sh['delivery_charge_source']??'—'}'),Text('Invoice Reference: ${sh['delivery_charge_invoice_ref']??'Not Verified'}'),
   ])),
   const Divider(),const Text('Seller Wallet Ledger',style:TextStyle(fontWeight:FontWeight.w900)),
   if(sellerLedger.isEmpty)const Text('No Seller Wallet Transactions Found'),
   for(final t in sellerLedger)Text('• Seller ${t['seller_id']} | ${t['transaction_type']} ${money(t['amount'])} | ${t['description']??''}'),
   const SizedBox(height:8),
   const Text('A Checkout Estimate Is Not A Final Carrier Invoice. Invoice Differences Must Be Verified Before Delivery Cost Is Marked Final.',style:TextStyle(fontSize:11,fontStyle:FontStyle.italic)),
  ]));
 });
}
class AdminOrderCancellationsPage extends StatefulWidget{const AdminOrderCancellationsPage({super.key});@override State<AdminOrderCancellationsPage> createState()=>_AdminOrderCancellationsPageState();}
class _AdminOrderCancellationsPageState extends State<AdminOrderCancellationsPage>{
 final db=Supabase.instance.client;bool loading=true,busy=false;String? error;List<Map<String,dynamic>> rows=[];
 @override void initState(){super.initState();load();}
 Future<void> load()async{setState(()=>loading=true);try{rows=List<Map<String,dynamic>>.from(await db.from('customer_order_cancellation_requests').select('id,order_id,customer_id,reason,status,created_at,order:orders!customer_order_cancellation_requests_order_id_fkey(subtotal,delivery_fee,total_amount,payment_method,payment_status,status)').eq('status','pending').order('created_at'));error=null;}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
 Future<void> review(Map<String,dynamic> r,String status)async{
  final o=r['order'] as Map? ?? {};
  final method=(o['payment_method']??'').toString().toLowerCase();final paid=['paid','captured','completed','success'].contains((o['payment_status']??'').toString().toLowerCase())&&!method.contains('cod')&&!method.contains('cash on delivery');
  final amount=TextEditingController(text:paid?(o['total_amount']??o['subtotal']??0).toString():'0');final note=TextEditingController();
  try{
   final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(status=='approved'?'Approve Cancellation':'Reject Cancellation'),content:Column(mainAxisSize:MainAxisSize.min,children:[Text('Order #${r['order_id'].toString().substring(0,8)}'),Text('Payment: ${o['payment_method']??'—'} • ${o['payment_status']??'—'}'),if(status=='approved'&&paid)Text('Refund To Original Payment Method: ₹${amount.text}'),TextField(controller:note,decoration:const InputDecoration(labelText:'Admin Note (Optional)'))]),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(status=='approved'?'Approve':'Reject'))]));
   if(ok!=true)return;
   final v=double.tryParse(amount.text.trim())??0;final maxRefund=(o['total_amount'] as num?)?.toDouble()??(((o['subtotal'] as num?)??0).toDouble()+((o['delivery_fee'] as num?)??0).toDouble());
   if(status=='approved'&&paid&&(v<=0||v>maxRefund))throw Exception('Refund amount must be greater than zero and no more than the order total.');
   setState(()=>busy=true);
   await db.rpc('admin_review_order_cancellation',params:{'p_request_id':r['id'],'p_status':status,'p_refund_amount':v,'p_admin_note':note.text.trim()});
   if(status=='approved'&&paid){
    final response=await db.functions.invoke('razorpay-payments',body:{'cancellation_request_id':r['id']},headers:{'x-action':'create-refund'});
    if(response.status<200||response.status>=300)throw Exception('Cancellation approved, but Razorpay Refund could not be started: ${response.data}');
   }
   await load();
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(status=='approved'?(paid?'Cancellation Approved. Razorpay Refund Initiated.':'Order Cancelled'):'Cancellation Request Rejected')));
  }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Action Failed: $e')));}finally{amount.dispose();note.dispose();if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Order Cancellations'),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):rows.isEmpty?const Center(child:Text('No Pending Cancellation Requests')):ListView(padding:const EdgeInsets.all(14),children:rows.map((r){final o=r['order'] as Map? ?? {};return Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Order #${r['order_id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),Text('Customer ID: ${r['customer_id']}'),Text('Reason: ${r['reason']}'),Text('Order Status: ${o['status']??'—'}'),Text('Payment: ${o['payment_method']??'—'} / ${o['payment_status']??'—'}'),Text('Order Total: ₹${o['subtotal']??'—'}'),const SizedBox(height:8),Row(children:[Expanded(child:OutlinedButton(onPressed:busy?null:()=>review(r,'rejected'),child:const Text('Reject'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:busy?null:()=>review(r,'approved'),child:const Text('Approve')))])])));}).toList()));
}
