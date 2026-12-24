import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'seller_portal.dart';
import 'delivery_portal.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
bool get supabaseConfigured => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (supabaseConfigured) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabasePublishableKey);
  }
  runApp(const WorklyFarmApp());
}

class WorklyFarmApp extends StatelessWidget {
  const WorklyFarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF176B3A);
    return MaterialApp(
        title: 'Workly Farm',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.system,
        theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.light), scaffoldBackgroundColor: const Color(0xFFF7F8F5), appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF7F8F5), elevation: 0)),
        darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.dark), scaffoldBackgroundColor: const Color(0xFF101512), appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF101512), elevation: 0), cardColor: const Color(0xFF1B241E)),
        home: const RevosHomePage(),
    );
  }
}


class RevosHomePage extends StatefulWidget {
  const RevosHomePage({super.key});
  @override State<RevosHomePage> createState()=>_RevosHomePageState();
}
class _RevosHomePageState extends State<RevosHomePage> with SingleTickerProviderStateMixin{
  int tab=0;String category='All',query='';bool loading=false;List<FarmProduct> products=demoProducts;List<Map<String,dynamic>> categoryRows=[];
  late final AnimationController _headerAnimation;
  @override void initState(){
    super.initState();
    _headerAnimation=AnimationController(vsync:this,duration:const Duration(milliseconds:2600))..repeat();
    _load();
  }
  @override void dispose(){_headerAnimation.dispose();super.dispose();}
  Future<void> _load()async{
    if(!supabaseConfigured)return;setState(()=>loading=true);
    try{final db=Supabase.instance.client;final rows=await db.from('products').select('id,seller_id,name,description,price,unit,available_quantity,image_paths,discount_percent,categories(name),seller_profiles(store_name,district,logo_url)').eq('status','active').order('created_at',ascending:false);final cats=await db.from('categories').select('id,name,image_url').eq('is_active',true).order('sort_order');
      if(mounted)setState(() { products=rows.map((r)=>FarmProduct.fromMap(r)).toList();categoryRows=List<Map<String,dynamic>>.from(cats); });
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Live catalogue unavailable; sample products are shown.')));}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> _auth()async{
    if(!supabaseConfigured){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Supabase is not configured.')));return;}
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,builder:(_)=>const _AuthSheet());
    if(mounted)setState((){});
  }
  Future<void> _add(FarmProduct p)async{
    if(!supabaseConfigured||p.id==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Sign in to add live products to cart.')));return;}
    final db=Supabase.instance.client;if(db.auth.currentUser==null){await _auth();return;}
    try{
      final existing=await db.from('cart_items').select('id,quantity').eq('user_id',db.auth.currentUser!.id).eq('product_id',p.id!).maybeSingle();
      if(existing==null){
        await db.from('cart_items').insert({'user_id':db.auth.currentUser!.id,'product_id':p.id,'quantity':1});
      }else{
        await db.from('cart_items').update({'quantity':((existing['quantity'] as num?)??0).toInt()+1}).eq('id',existing['id']);
      }
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cart quantity updated')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cart update failed: $e')));}
  }
  @override Widget build(BuildContext context){
    final list=products.where((p)=>(category=='All'||p.category==category)&&p.name.toLowerCase().contains(query.toLowerCase())).toList();
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      body:SafeArea(child:IndexedStack(index:tab,children:[_home(list),_categories(),const _OrdersPage(),_AccountPage(onSignIn:_auth)])),
      bottomNavigationBar:NavigationBar(backgroundColor:Theme.of(context).colorScheme.surface,selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const[
        NavigationDestination(icon:Icon(Icons.storefront_outlined),selectedIcon:Icon(Icons.storefront),label:'Home'),
        NavigationDestination(icon:Icon(Icons.grid_view_rounded),label:'Categories'),
        NavigationDestination(icon:Icon(Icons.receipt_long_outlined),label:'Orders'),
        NavigationDestination(icon:Icon(Icons.menu,size:27),label:'More')]));
  }
  Widget _home(List<FarmProduct> list)=>RefreshIndicator(onRefresh:_load,child:CustomScrollView(slivers:[
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,8,18,14),child:Row(children:[
      AnimatedBuilder(
        animation:_headerAnimation,
        builder:(context,child)=>Container(
            width:40,height:40,alignment:Alignment.center,
            decoration:BoxDecoration(
              color:Theme.of(context).colorScheme.surface,
              borderRadius:BorderRadius.circular(13),
              boxShadow:[BoxShadow(color:const Color(0xFF176B3A).withOpacity(.10+.08*_headerAnimation.value),blurRadius:10,spreadRadius:1)],
            ),
            child:child,
          ),
        child:ClipRRect(
          borderRadius:BorderRadius.circular(10),
          child:Image.network(
            'https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/WORKLY%20FARM%20Logo/file_00000000dfec8211b8f88ea7ddb81e59.png',
            fit:BoxFit.contain,width:38,height:38,
            errorBuilder:(_,__,___)=>const Icon(Icons.agriculture,color:Color(0xFF176B3A),size:29),
          ),
        ),
      ),
      const SizedBox(width:9),
      Expanded(child:AnimatedBuilder(
        animation:_headerAnimation,
        builder:(context,child)=>Opacity(
          opacity:.92+(.08*_headerAnimation.value),
          child:child,
        ),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
          ShaderMask(
            shaderCallback:(bounds)=>LinearGradient(
              colors:const [Color(0xFF145C32),Color(0xFF55A630),Color(0xFFE4A51A),Color(0xFF145C32)],
              stops:[0,.35+.2*_headerAnimation.value,.65+.2*_headerAnimation.value,1],
            ).createShader(bounds),
            child:const Text('Workly Farm',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
              style:TextStyle(color:Colors.white,fontSize:15,fontWeight:FontWeight.w900,letterSpacing:.25)),
          ),
          Text('Farm fresh. Fair prices.',maxLines:1,overflow:TextOverflow.ellipsis,
            style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:10,fontWeight:FontWeight.w500)),
        ]),
      )),
      IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SavedProductsPage())),icon:const Icon(Icons.favorite_border),tooltip:'Wishlist'),
      IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CartPage())),icon:const Icon(Icons.shopping_bag_outlined)),
      ]))),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:TextField(onChanged:(v)=>setState(()=>query=v),
      decoration:InputDecoration(hintText:'Search products, crops and grains',prefixIcon:const Icon(Icons.search),filled:true,fillColor:Theme.of(context).colorScheme.surface,
      border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:const BorderSide(color:Color(0xFFE7ECE5))))))),
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
        child: Container(
          height: 170,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF104D2C), Color(0xFF2F8750), Color(0xFF79A94F)],
            ),
          ),
          child: Stack(
            children: [
              const Positioned(
                right: 0,
                bottom: -12,
                child: Icon(Icons.eco, size: 115, color: Color(0x337FFFFF)),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0x33FFFFFF),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'THE FARMER MARKETPLACE',
                      style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1),
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Fresh from farms,\\nstraight to you.',
                    style: TextStyle(color: Colors.white, fontSize: 23, height: 1.08, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Discover quality crops at fair prices',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,20,18,10),child:Row(children:[
      const Expanded(child:Text('Shop by category',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900))),
      TextButton(onPressed:()=>setState(()=>tab=1),child:const Text('View all'))
    ]))),
    SliverToBoxAdapter(child:SizedBox(height:92,child:ListView.separated(padding:const EdgeInsets.symmetric(horizontal:18),scrollDirection:Axis.horizontal,itemCount:categoryRows.length,separatorBuilder:(_,__)=>const SizedBox(width:12),itemBuilder:(ctx,i){
      final row=categoryRows[i];final cat=row['name'].toString();final logo=row['image_url']?.toString()??'';
      return GestureDetector(onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>CategoryProductsPage(category:cat,products:products.where((p)=>p.category.toLowerCase()==cat.toLowerCase()).toList(),onAdd:_add))),child:SizedBox(width:68,child:Column(children:[
        Container(width:58,height:58,alignment:Alignment.center,decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(18),border:Border.all(color:category==cat?const Color(0xFF176B3A):Theme.of(context).dividerColor)),child:logo.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(16),child:Image.network(logo,width:58,height:58,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Text(_emojiFor(cat),style:const TextStyle(fontSize:27)))):Text(_emojiFor(cat),style:const TextStyle(fontSize:27))),
        const SizedBox(height:6),Text(cat,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),maxLines:1,overflow:TextOverflow.ellipsis)])));
    }))),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,20,18,12),child:Row(children:[const Expanded(child:Text('Popular products',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900))),if(loading)const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)),Text(list.length.toString()+' items',style:const TextStyle(color:Color(0xFF788178),fontSize:11))]))),
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      sliver: SliverGrid(
        delegate: SliverChildBuilderDelegate((ctx, i) {
          final p = list[i];
          return InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => ProductDetailsPage(product: p, onAdd: () => _add(p)),
            )),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Container(
                    width: double.infinity,
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    alignment: Alignment.center,
                    child: p.imageUrl == null
                      ? Text(p.emoji, style: const TextStyle(fontSize: 52))
                      : Image.network(p.imageUrl!, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Text(p.emoji, style: const TextStyle(fontSize: 52))),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    if (p.sellerName != null || p.sellerLogoUrl != null) ...[
                      const SizedBox(height: 5),
                      Row(children: [
                        CircleAvatar(
                          radius: 10,
                          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                          backgroundImage: (p.sellerLogoUrl?.isNotEmpty ?? false) ? NetworkImage(p.sellerLogoUrl!) : null,
                          child: (p.sellerLogoUrl?.isNotEmpty ?? false) ? null : const Icon(Icons.storefront, size: 12),
                        ),
                        const SizedBox(width: 5),
                        Expanded(child: Text(p.sellerName ?? 'Seller', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant))),
                      ]),
                    ],
                    const SizedBox(height: 4),
                    Text('₹${p.discountPercent>0?(p.price*(1-p.discountPercent/100)).toStringAsFixed(2):p.price} / ${p.unit}',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF176B3A))),
                    if(p.discountPercent>0)Text('${p.discountPercent.toStringAsFixed(0)}% OFF',style:const TextStyle(fontSize:10,color:Colors.deepOrange,fontWeight:FontWeight.w800)),
                    const SizedBox(height: 7),
                    SizedBox(
                      width: double.infinity, height: 32,
                      child: OutlinedButton(
                        onPressed: () => _add(p),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF176B3A),
                          side: const BorderSide(color: Color(0xFFB7D3B8)),
                          padding: EdgeInsets.zero,
                        ),
                        child: const Text('Add to cart', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          );
        }, childCount: list.length),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: .70,
        ),
      ),
    ),
    SliverToBoxAdapter(child: list.isEmpty ? const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No matching products found'))) : const SizedBox.shrink()),
  ]));
  Widget _categories()=>Scaffold(
    backgroundColor:Theme.of(context).scaffoldBackgroundColor,
    appBar:AppBar(title:const Text('Categories',style:TextStyle(fontWeight:FontWeight.w900))),
    body:categoryRows.isEmpty?const Center(child:Text('No active categories yet')):GridView.builder(
      padding:const EdgeInsets.all(16),
      gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:1.45),
      itemCount:categoryRows.length,
      itemBuilder:(context,index){
        final row=categoryRows[index];final c=row['name'].toString();final logo=row['image_url']?.toString()??'';
        final count=products.where((p)=>p.category.toLowerCase()==c.toLowerCase()).length;
        return Card(color:Theme.of(context).colorScheme.surface,elevation:0,child:InkWell(
          borderRadius:BorderRadius.circular(16),
          onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>CategoryProductsPage(category:c,products:products.where((p)=>p.category.toLowerCase()==c.toLowerCase()).toList(),onAdd:_add))),
          child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisAlignment:MainAxisAlignment.center,children:[
            logo.isNotEmpty?Image.network(logo,width:44,height:44,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Text(_emojiFor(c),style:const TextStyle(fontSize:30))):Text(_emojiFor(c),style:const TextStyle(fontSize:30)),
            const SizedBox(height:8),
            Text(c,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:15)),
            Text('$count products',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
          ])),
        ));
      },
    ),
  );
}

class SavedProductsPage extends StatefulWidget {
  const SavedProductsPage({super.key});
  @override State<SavedProductsPage> createState()=>_SavedProductsPageState();
}
class _SavedProductsPageState extends State<SavedProductsPage>{
  late Future<List<FarmProduct>> saved;
  @override void initState(){super.initState();saved=_load();}
  Future<List<FarmProduct>> _load()async{
    final user=Supabase.instance.client.auth.currentUser;
    if(user==null)return [];
    final rows=await Supabase.instance.client.from('product_favorites')
      .select('products(id,name,description,price,unit,available_quantity,image_paths,categories(name),seller_profiles(store_name,district,logo_url))')
      .eq('user_id',user.id).order('created_at',ascending:false);
    return rows.map((r)=>r['products']).whereType<Map<String,dynamic>>().map(FarmProduct.fromMap).toList();
  }
  Future<void> _add(FarmProduct p)async{
    final user=Supabase.instance.client.auth.currentUser;
    if(user==null||p.id==null)return;
    try{
      await Supabase.instance.client.from('cart_items').upsert({'user_id':user.id,'product_id':p.id,'quantity':1},onConflict:'user_id,product_id');
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Added to cart')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cart update failed: '+e.toString())));}
  }
  @override Widget build(BuildContext context){
    if(!supabaseConfigured||Supabase.instance.client.auth.currentUser==null){
      return Scaffold(appBar:AppBar(title:const Text('Wishlist')),body:const Center(child:Text('Sign in to view saved products.')));
    }
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,appBar:AppBar(title:const Text('Wishlist')),
      body:FutureBuilder<List<FarmProduct>>(future:saved,builder:(context,snapshot){
        if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(snapshot.hasError)return Center(child:Text('Wishlist unavailable: '+snapshot.error.toString()));
        final products=snapshot.data??[];
        if(products.isEmpty)return const Center(child:Text('No saved products yet.'));
        return ListView.separated(padding:const EdgeInsets.all(16),itemCount:products.length,
          separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(context,index){
            final p=products[index];
            return Card(color:Theme.of(context).colorScheme.surface,elevation:0,child:ListTile(
              leading:CircleAvatar(backgroundColor:const Color(0xFFEFF5ED),child:Text(p.emoji)),
              title:Text(p.name,style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text('₹'+p.price.toString()+' / '+p.unit),
              onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>_add(p)))),
              trailing:IconButton(onPressed:()async{
                await Supabase.instance.client.from('product_favorites').delete()
                  .eq('user_id',Supabase.instance.client.auth.currentUser!.id).eq('product_id',p.id!);
                if(mounted)setState(()=>saved=_load());
              },icon:const Icon(Icons.favorite,color:Colors.red)),
            ));
          });
      }));
  }
}

class ProductDetailsPage extends StatefulWidget {
  const ProductDetailsPage({super.key,required this.product,required this.onAdd});
  final FarmProduct product;
  final Future<void> Function() onAdd;
  @override State<ProductDetailsPage> createState()=>_ProductDetailsPageState();
}
class _ProductDetailsPageState extends State<ProductDetailsPage>{
  bool favorite=false,loading=true,saving=false,canReview=false;
  List<Map<String,dynamic>> reviews=[];
  List<Map<String,dynamic>> productOrders=[];
  int rating=5;
  final reviewText=TextEditingController();
  @override void initState(){super.initState();_load();}
  @override void dispose(){reviewText.dispose();super.dispose();}
  Future<void> _load()async{
    if(!supabaseConfigured||widget.product.id==null){setState(()=>loading=false);return;}
    try{
      final rows=await Supabase.instance.client.from('product_reviews').select('id,rating,review_text,created_at').eq('product_id',widget.product.id!).order('created_at',ascending:false);
      final user=Supabase.instance.client.auth.currentUser;
      var isFav=false;
      if(user!=null){
        final fav=await Supabase.instance.client.from('product_favorites').select('product_id').eq('user_id',user.id).eq('product_id',widget.product.id!).maybeSingle();
        isFav=fav!=null;
        final customerOrders=await Supabase.instance.client.from('orders')
          .select('id,status,created_at,delivery_assignments(id,status,proof_note,delivery_partner_profiles(full_name,phone))')
          .eq('customer_id',user.id).order('created_at',ascending:false);
        final orderIds=customerOrders.map((o)=>o['id']).toList();
        if(orderIds.isNotEmpty){
          final purchased=await Supabase.instance.client.from('order_items')
            .select('id,order_id').eq('product_id',widget.product.id!).inFilter('order_id',orderIds);
          canReview=purchased.isNotEmpty;
          final purchasedIds=purchased.map((item)=>item['order_id'].toString()).toSet();
          productOrders=List<Map<String,dynamic>>.from(customerOrders
            .where((order)=>purchasedIds.contains(order['id'].toString())));
        }
      }
      if(mounted)setState((){reviews=List<Map<String,dynamic>>.from(rows);favorite=isFav;loading=false;});
    }catch(e){if(mounted)setState(()=>loading=false);}
  }
  Future<void> _toggleFavorite()async{
    final user=Supabase.instance.client.auth.currentUser;
    if(user==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Sign in to save favourites.')));return;}
    final next=!favorite;setState(()=>favorite=next);
    try{
      final q=Supabase.instance.client.from('product_favorites');
      if(next){await q.insert({'user_id':user.id,'product_id':widget.product.id});}
      else{await q.delete().eq('user_id',user.id).eq('product_id',widget.product.id!);}
    }catch(e){if(mounted){setState(()=>favorite=!next);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not update favourites: $e')));}}
  }
  Future<void> _submitReview()async{
    final user=Supabase.instance.client.auth.currentUser;
    if(user==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Sign in to write a review.')));return;}
    if(reviewText.text.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Write a short review first.')));return;}
    setState(()=>saving=true);
    try{
      await Supabase.instance.client.from('product_reviews').upsert({
        'product_id':widget.product.id,'customer_id':user.id,'rating':rating,'review_text':reviewText.text.trim()
      },onConflict:'product_id,customer_id');
      reviewText.clear();await _load();
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Review saved.')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Review could not be saved. Only customers who purchased this product can review it. $e')));}
    finally{if(mounted)setState(()=>saving=false);}
  }
  @override Widget build(BuildContext context){
    final p=widget.product;
    final avg=reviews.isEmpty?0.0:reviews.map((r)=>(r['rating'] as num).toDouble()).reduce((a,b)=>a+b)/reviews.length;
    final unitPrice=p.discountPercent>0?p.price*(1-p.discountPercent/100):p.price;
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,appBar:AppBar(title:const Text('Product details'),actions:[
      IconButton(onPressed:_toggleFavorite,icon:Icon(favorite?Icons.favorite:Icons.favorite_border,color:favorite?Colors.red:null))
    ]),body:ListView(padding:const EdgeInsets.only(bottom:18),children:[
      AspectRatio(aspectRatio:1.12,child:Container(color:const Color(0xFFEFF5EC),alignment:Alignment.center,
        child:p.imageUrl==null?Text(p.emoji,style:const TextStyle(fontSize:100)):Image.network(p.imageUrl!,fit:BoxFit.cover,width:double.infinity,
          errorBuilder:(_,__,___)=>Text(p.emoji,style:const TextStyle(fontSize:100))))),
      Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(p.category.toUpperCase(),style:const TextStyle(color:Color(0xFF43834C),fontSize:11,fontWeight:FontWeight.w800,letterSpacing:1)),
        const SizedBox(height:6),Text(p.name,style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),
        const SizedBox(height:8),Row(children:[
          Text('₹'+(p.discountPercent>0?(p.price*(1-p.discountPercent/100)).toStringAsFixed(2):p.price.toString())+' / '+p.unit,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900,color:Color(0xFF176B3A))),
          if(p.discountPercent>0)Padding(padding:const EdgeInsets.only(left:8),child:Text(p.discountPercent.toStringAsFixed(0)+'% OFF • MRP ₹'+p.price.toString(),style:const TextStyle(fontSize:11,color:Colors.deepOrange,fontWeight:FontWeight.w800))),
          const Spacer(),const Icon(Icons.star_rounded,color:Color(0xFFFFB300),size:19),
          Text(reviews.isEmpty?'No reviews':avg.toStringAsFixed(1)+' ('+reviews.length.toString()+')',style:const TextStyle(fontWeight:FontWeight.w700))
        ]),
        const SizedBox(height:14),Text(p.description?.isNotEmpty==true?p.description!:'Fresh farm listing. Contact the seller for more product information.',style:const TextStyle(fontSize:14,height:1.5)),
        const SizedBox(height:12),Row(children:[
          const Icon(Icons.inventory_2_outlined,size:18,color:Color(0xFF667267)),const SizedBox(width:7),
          Text(p.availableQuantity==null?'Stock details unavailable':'Available: '+p.availableQuantity.toString()+' '+p.unit,style:const TextStyle(fontWeight:FontWeight.w600))
        ]),
        if(p.sellerName!=null||p.sellerDistrict!=null||p.sellerLogoUrl!=null)Padding(padding:const EdgeInsets.only(top:10),child:Row(children:[
          CircleAvatar(radius:17,backgroundColor:Theme.of(context).colorScheme.surfaceContainerHighest,
            backgroundImage:(p.sellerLogoUrl?.isNotEmpty??false)?NetworkImage(p.sellerLogoUrl!):null,
            child:(p.sellerLogoUrl?.isNotEmpty??false)?null:const Icon(Icons.storefront,size:18)),
          const SizedBox(width:9),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(p.sellerName??'Verified seller',style:const TextStyle(fontWeight:FontWeight.w800)),
            if(p.sellerDistrict!=null)Text(p.sellerDistrict!,style:Theme.of(context).textTheme.bodySmall),
          ])),
        ])),
        if(productOrders.isNotEmpty)...[
          const Divider(height:30),
          const Text('Order & delivery tracking',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
          const SizedBox(height:10),
          ...productOrders.map((order){
            final assignments=order['delivery_assignments'] is List?order['delivery_assignments'] as List:<dynamic>[];
            final assignment=assignments.isNotEmpty&&assignments.first is Map?assignments.first as Map:null;
            final partner=assignment?['delivery_partner_profiles'] is Map?assignment!['delivery_partner_profiles'] as Map:<String,dynamic>{};
            final deliveryStatus=(assignment?['status']??order['status']??'order placed').toString().replaceAll('_',' ');
            return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Order #${order['id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900)),
              const SizedBox(height:5),
              Text('Current status: ${deliveryStatus.toUpperCase()}',style:TextStyle(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w700)),
              if(assignment!=null)Text('Delivery partner: ${partner['full_name']??'Assigned'}'),
              if(assignment!=null)Text('Delivery contact: ${partner['phone']??'Not shared'}'),
              if(assignment!=null)StreamBuilder<List<Map<String,dynamic>>>(
                stream:Supabase.instance.client.from('delivery_location_updates').stream(primaryKey:['id'])
                  .eq('assignment_id',assignment['id'].toString()).order('recorded_at',ascending:false),
                builder:(context,snapshot){
                  final points=snapshot.data??[];
                  if(points.isEmpty)return const Padding(padding:EdgeInsets.only(top:6),child:Text('Live location will appear when the delivery partner starts sharing GPS.'));
                  final point=points.first;
                  final lat=(point['latitude'] as num).toDouble(),lng=(point['longitude'] as num).toDouble();
                  return Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[
                    Text('Live GPS: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'),
                    TextButton(onPressed:()=>launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),mode:LaunchMode.externalApplication),child:const Text('Open map')),
                  ]);
                },
              ),
              if(assignment==null)const Text('Delivery partner assignment is pending.'),
              if(assignment?['proof_note']!=null&&assignment!['proof_note'].toString().isNotEmpty)
                Text('Delivery update: ${assignment['proof_note']}'),
            ])));
          }),
        ],
        const Divider(height:32),Row(children:[const Expanded(child:Text('Customer reviews',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900))),Text(reviews.length.toString()+' reviews',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant))]),
        if(loading)const Padding(padding:EdgeInsets.all(16),child:Center(child:CircularProgressIndicator())),
        if(!loading&&reviews.isEmpty)const Padding(padding:EdgeInsets.symmetric(vertical:14),child:Text('No reviews yet. Be the first verified buyer to share feedback.')),
        ...reviews.map((r)=>ListTile(contentPadding:EdgeInsets.zero,leading:const CircleAvatar(child:Icon(Icons.person_outline)),
          title:const Text('Verified customer'),subtitle:Text(r['review_text']?.toString()??''),
          trailing:Text('★ '+r['rating'].toString(),style:const TextStyle(fontWeight:FontWeight.w900,color:Color(0xFFB77900))))),
        if(supabaseConfigured&&p.id!=null)...[
          const Divider(height:30),
          if(canReview)...[
            const Text('Write a review',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
            const SizedBox(height:8),Row(children:List.generate(5,(i)=>IconButton(onPressed:()=>setState(()=>rating=i+1),
              icon:Icon(i<rating?Icons.star:Icons.star_border,color:const Color(0xFFFFB300))))),
            TextField(controller:reviewText,maxLines:3,decoration:const InputDecoration(hintText:'Share your experience',border:OutlineInputBorder())),
            const SizedBox(height:10),SizedBox(width:double.infinity,child:OutlinedButton(onPressed:saving?null:_submitReview,child:Text(saving?'Saving...':'Submit review')))
          ] else Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(Supabase.instance.client.auth.currentUser==null?'Sign in and purchase this product to leave a verified review.':'Purchase this product first to leave a verified review.',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant)))
        ]
      ]))
    ]),
    bottomNavigationBar:SafeArea(top:false,child:Padding(
      padding:const EdgeInsets.fromLTRB(16,8,16,8),
      child:Row(children:[
        Expanded(child:OutlinedButton.icon(
          onPressed:()async{await widget.onAdd();},
          icon:const Icon(Icons.shopping_cart_outlined),
          label:const Text('Add to cart',maxLines:1),
          style:OutlinedButton.styleFrom(minimumSize:const Size(0,54),side:BorderSide(color:Theme.of(context).colorScheme.primary,width:1.4),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
        )),
        const SizedBox(width:10),
        Expanded(child:FilledButton(
          onPressed:()async{await widget.onAdd();if(mounted)Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CartPage()));},
          style:FilledButton.styleFrom(backgroundColor:const Color(0xFFFFD600),foregroundColor:const Color(0xFF202020),minimumSize:const Size(0,54),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
          child:Text('Buy at ₹${unitPrice.toStringAsFixed(0)}',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w900)),
        )),
      ]),
    )),
  );
  }
}

class FarmProduct {
  const FarmProduct({
    required this.name,
    required this.category,
    required this.price,
    required this.unit,
    required this.emoji,
    required this.tag,
    this.id,
    this.sellerId,
    this.discountPercent = 0,
    this.imageUrl,
    this.description,
    this.availableQuantity,
    this.sellerName,
    this.sellerDistrict,
    this.sellerLogoUrl,
  });

  final String? id;
  final String? sellerId;
  final num discountPercent;
  final String? imageUrl;
  final String name;
  final String category;
  final num price;
  final String unit;
  final String emoji;
  final String tag;
  final String? description;
  final num? availableQuantity;
  final String? sellerName;
  final String? sellerDistrict;
  final String? sellerLogoUrl;

  factory FarmProduct.fromMap(Map<String, dynamic> row) {
    final categoryName = (row['categories'] is Map)
        ? (row['categories']['name']?.toString() ?? 'Farm products')
        : 'Farm products';
    return FarmProduct(
      id: row['id']?.toString(),
      sellerId: row['seller_id']?.toString(),
      discountPercent: (row['discount_percent'] as num?) ?? 0,
      imageUrl: (row['image_paths'] is List && (row['image_paths'] as List).isNotEmpty) ? row['image_paths'][0]?.toString() : null,
      name: row['name']?.toString() ?? 'Farm product',
      category: categoryName,
      price: (row['price'] as num?) ?? 0,
      unit: row['unit']?.toString() ?? 'kg',
      emoji: _emojiFor(categoryName),
      tag: 'Verified listing',
      description: row['description']?.toString(),
      availableQuantity: row['available_quantity'] as num?,
      sellerName: row['seller_profiles'] is Map ? row['seller_profiles']['store_name']?.toString() : null,
      sellerDistrict: row['seller_profiles'] is Map ? row['seller_profiles']['district']?.toString() : null,
      sellerLogoUrl: row['seller_profiles'] is Map ? row['seller_profiles']['logo_url']?.toString() : null,
    );
  }
}

String _emojiFor(String category) {
  switch (category.toLowerCase()) {
    case 'grains': return '🌾';
    case 'pulses': return '🫘';
    case 'fruits': return '🍎';
    case 'vegetables': return '🥬';
    case 'oilseeds': return '🥜';
    case 'spices': return '🌶️';
    default: return '🌱';
  }
}

const demoProducts = <FarmProduct>[
  FarmProduct(name: 'Premium Wheat', category: 'Grains', price: 2650, unit: 'quintal', emoji: '🌾', tag: 'Fresh harvest'),
  FarmProduct(name: 'Basmati Rice', category: 'Grains', price: 4200, unit: 'quintal', emoji: '🍚', tag: 'Quality checked'),
  FarmProduct(name: 'Groundnut', category: 'Oilseeds', price: 5800, unit: 'quintal', emoji: '🥜', tag: 'Direct from farm'),
  FarmProduct(name: 'Fresh Onion', category: 'Vegetables', price: 24, unit: 'kg', emoji: '🧅', tag: 'New arrival'),
  FarmProduct(name: 'Yellow Maize', category: 'Grains', price: 2250, unit: 'quintal', emoji: '🌽', tag: 'Bulk available'),
  FarmProduct(name: 'Red Chilli', category: 'Spices', price: 145, unit: 'kg', emoji: '🌶️', tag: 'Sun dried'),
];

class FarmHomePage extends StatefulWidget {
  const FarmHomePage({super.key});

  @override
  State<FarmHomePage> createState() => _FarmHomePageState();
}

class _FarmHomePageState extends State<FarmHomePage> {
  int tab = 0;
  String category = 'All';
  String query = '';
  bool loading = false;
  List<FarmProduct> products = demoProducts;
  final categories = const ['All', 'Grains', 'Pulses', 'Vegetables', 'Fruits', 'Oilseeds', 'Spices'];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    if (!supabaseConfigured) return;
    setState(() => loading = true);
    try {
      final rows = await Supabase.instance.client
          .from('products')
          .select('id,name,price,unit,image_paths,categories(name)')
          .eq('status', 'active')
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() => products = rows.map((row) => FarmProduct.fromMap(row)).toList());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load live products. Showing sample catalogue.')),
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _addToCart(FarmProduct product) async {
    if (!supabaseConfigured || product.id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connect Supabase and sign in to use the live cart.')),
      );
      return;
    }
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) {
      await _showAuth();
      return;
    }
    try {
      await client.from('cart_items').upsert({
        'user_id': client.auth.currentUser!.id,
        'product_id': product.id,
        'quantity': 1,
      }, onConflict: 'user_id,product_id');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to cart')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cart update failed: $error')));
      }
    }
  }

  Future<void> _showAuth() async {
    if (!supabaseConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add Supabase URL and publishable key to enable account sign-in.')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AuthSheet(),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final filtered = products.where((p) {
      final matchesCategory = category == 'All' || p.category == category;
      final matchesQuery = p.name.toLowerCase().contains(query.toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.agriculture, color: Color(0xFF176B3A), size: 28),
          SizedBox(width: 8),
          Text('WORKLY FARM', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.4)),
        ]),
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _CartPage())),
            icon: const Icon(Icons.shopping_cart_outlined),
            tooltip: 'Cart',
          ),
          IconButton(onPressed: _loadProducts, icon: const Icon(Icons.refresh), tooltip: 'Refresh products'),
          IconButton(onPressed: _showAuth, icon: const Icon(Icons.person_outline), tooltip: 'Account'),
        ],
      ),
      body: IndexedStack(index: tab, children: [
        _home(filtered),
        _categoriesPage(),
        const _OrdersPage(),
        _AccountPage(onSignIn: _showAuth),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), label: 'Categories'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Account'),
        ],
      ),
    );
  }

  Widget _home(List<FarmProduct> filtered) {
    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: InputDecoration(
              hintText: 'Search wheat, rice, vegetables...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surface,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
        )),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(colors: [Color(0xFF145B32), Color(0xFF398B4E)]),
            ),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('FROM FARM TO YOU', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, letterSpacing: 1.1)),
              SizedBox(height: 8),
              Text('Buy fresh. Sell better.', style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900)),
              SizedBox(height: 6),
              Text('A marketplace built for Indian agriculture.', style: TextStyle(color: Colors.white)),
            ]),
          ),
        )),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Shop by category', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            TextButton(onPressed: () => setState(() => tab = 1), child: const Text('See all')),
          ]),
        )),
        SliverToBoxAdapter(child: SizedBox(height: 92, child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: categories.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final item = categories[index];
            return ChoiceChip(
              label: Text(item),
              selected: category == item,
              onSelected: (_) => setState(() => category = item),
            );
          },
        ))),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(children: [
            const Expanded(child: Text('Popular products', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            if (loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
        )),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _ProductCard(product: filtered[index], onAdd: () => _addToCart(filtered[index])),
              childCount: filtered.length,
            ),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.78,
            ),
          ),
        ),
        if (filtered.isEmpty) const SliverToBoxAdapter(child: Padding(
          padding: EdgeInsets.all(30), child: Center(child: Text('No products found')),
        )),
      ]),
    );
  }

  Widget _categoriesPage() => ListView(
    padding: const EdgeInsets.all(16),
    children: categories.where((item) => item != 'All').map((item) => Card(
      child: ListTile(
        leading: CircleAvatar(backgroundColor: const Color(0xFFE8F2E8), child: Text(_emojiFor(item))),
        title: Text(item, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() { category = item; tab = 0; }),
      ),
    )).toList(),
  );
}


class _CartPage extends StatefulWidget {
  const _CartPage();
  @override
  State<_CartPage> createState() => _CartPageState();
}
class _CartPageState extends State<_CartPage> {
  late Future<List<Map<String, dynamic>>> cartFuture;
  final Razorpay _razorpay = Razorpay();
  @override
  void initState() {
    super.initState();
    cartFuture = _loadCart();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
  }
  @override
  void dispose() { _razorpay.clear(); super.dispose(); }
  void _handlePaymentSuccess(PaymentSuccessResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Payment submitted. Waiting for verified Razorpay webhook confirmation.'),
    ));
    _refresh();
  }
  void _handlePaymentError(PaymentFailureResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Payment not completed: ${response.message ?? 'Please retry from your orders.'}'),
    ));
    _refresh();
  }
  void _handleExternalWallet(ExternalWalletResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('External wallet selected: ${response.walletName ?? 'wallet'}'),
    ));
  }
  Future<List<Map<String, dynamic>>> _loadCart() async {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) return [];
    final rows = await Supabase.instance.client.from('cart_items')
        .select('id,quantity,products(name,price,unit)').order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
  void _refresh() { if (mounted) setState(() => cartFuture = _loadCart()); }
  Future<void> _changeQuantity(String id, num quantity) async {
    try {
      if (quantity <= 0) {
        await Supabase.instance.client.from('cart_items').delete().eq('id', id);
      } else {
        await Supabase.instance.client.from('cart_items').update({'quantity': quantity}).eq('id', id);
      }
      _refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cart update failed: $e')));
    }
  }
  Future<void> _checkout() async {
    final db=Supabase.instance.client; final user=db.auth.currentUser; if(user==null)return;
    final rows=List<Map<String,dynamic>>.from(await db.from('customer_addresses').select('*').eq('user_id',user.id).order('is_default',ascending:false).order('created_at',ascending:false));
    String? selectedId=rows.isEmpty?null:rows.first['id'].toString(); bool adding=rows.isEmpty; bool makeDefault=rows.isEmpty; var paymentMethod='cod';
    final label=TextEditingController(text:'Home'),name=TextEditingController(),phone=TextEditingController(),line1=TextEditingController(),line2=TextEditingController(),landmark=TextEditingController(),city=TextEditingController(),district=TextEditingController(),state=TextEditingController(),pin=TextEditingController();
    final profile=await db.from('profiles').select('full_name,phone').eq('id',user.id).maybeSingle(); name.text=(profile?['full_name']??'').toString(); phone.text=(profile?['phone']??'').toString();
    try{
      final result=await showDialog<Map<String,dynamic>>(context:context,barrierDismissible:false,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
        title:const Text('Delivery address'),
        content:SizedBox(width:440,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          if(rows.isNotEmpty&&!adding)...[
            const Text('Choose a saved address',style:TextStyle(fontWeight:FontWeight.w800)),
            DropdownButtonFormField<String>(value:selectedId,isExpanded:true,decoration:const InputDecoration(labelText:'Saved address'),items:rows.map((r)=>DropdownMenuItem(value:r['id'].toString(),child:Text('${r['label']} • ${r['recipient_name']} • ${r['pincode']}',overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>setDialogState(()=>selectedId=v)),
            OutlinedButton.icon(onPressed:()=>setDialogState(()=>adding=true),icon:const Icon(Icons.add),label:const Text('Add another address')),
          ],
          if(adding)...[
            if(rows.isNotEmpty)TextButton.icon(onPressed:()=>setDialogState(()=>adding=false),icon:const Icon(Icons.arrow_back),label:const Text('Choose saved address')),
            TextField(controller:label,decoration:const InputDecoration(labelText:'Address label (Home / Work)')),
            TextField(controller:name,decoration:const InputDecoration(labelText:'Full name')),
            TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Mobile number')),
            TextField(controller:line1,decoration:const InputDecoration(labelText:'House / street / village')),
            TextField(controller:line2,decoration:const InputDecoration(labelText:'Area / address line 2 (optional)')),
            TextField(controller:landmark,decoration:const InputDecoration(labelText:'Landmark (optional)')),
            TextField(controller:city,decoration:const InputDecoration(labelText:'City')),
            TextField(controller:district,decoration:const InputDecoration(labelText:'District')),
            TextField(controller:state,decoration:const InputDecoration(labelText:'State')),
            TextField(controller:pin,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'6-digit PIN code')),
            CheckboxListTile(contentPadding:EdgeInsets.zero,value:makeDefault,onChanged:(v)=>setDialogState(()=>makeDefault=v??false),title:const Text('Save as default address')),
          ],
          const SizedBox(height:12),const Text('Payment method',style:TextStyle(fontWeight:FontWeight.w800)),
          RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'cod',groupValue:paymentMethod,onChanged:(v)=>setDialogState(()=>paymentMethod=v!),title:const Text('Cash on Delivery')),
          RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'razorpay',groupValue:paymentMethod,onChanged:(v)=>setDialogState(()=>paymentMethod=v!),title:const Text('Online payment • UPI / Cards / Netbanking')),
        ]))),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
          FilledButton(onPressed:(){
            if(adding){
              final valid=name.text.trim().isNotEmpty&&RegExp(r'^[6-9][0-9]{9}$').hasMatch(phone.text.trim())&&line1.text.trim().isNotEmpty&&city.text.trim().isNotEmpty&&state.text.trim().isNotEmpty&&RegExp(r'^[0-9]{6}$').hasMatch(pin.text.trim());
              if(!valid){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Please complete name, valid mobile, address, city, state and 6-digit PIN.')));return;}
              Navigator.pop(ctx,{'new':true,'payment':paymentMethod});
            }else if(selectedId!=null){Navigator.pop(ctx,{'id':selectedId,'payment':paymentMethod});}
            else{ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Select or add a delivery address.')));}
          },child:Text(paymentMethod=='cod'?'Place COD order':'Continue to payment'))
        ],
      )));
      if(result==null)return; Map<String,dynamic> addressData;
      if(result['new']==true){
        if(makeDefault)await db.from('customer_addresses').update({'is_default':false}).eq('user_id',user.id);
        final inserted=await db.from('customer_addresses').insert({'user_id':user.id,'label':label.text.trim().isEmpty?'Home':label.text.trim(),'recipient_name':name.text.trim(),'phone':phone.text.trim(),'address_line1':line1.text.trim(),'address_line2':line2.text.trim(),'landmark':landmark.text.trim(),'city':city.text.trim(),'district':district.text.trim(),'state':state.text.trim(),'pincode':pin.text.trim(),'is_default':makeDefault}).select().single();
        addressData=Map<String,dynamic>.from(inserted);
      }else{addressData=rows.firstWhere((r)=>r['id'].toString()==result['id']);}
      final snapshot={'name':addressData['recipient_name'],'phone':addressData['phone'],'address':[addressData['address_line1'],addressData['address_line2'],addressData['landmark']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', '),'city':addressData['city'],'district':addressData['district']??addressData['city'],'state':addressData['state'],'pincode':addressData['pincode']};
      final orderId=await db.rpc('place_order_from_cart_with_method',params:{'p_delivery_address':snapshot,'p_payment_method':result['payment']}); _refresh();
      if(result['payment']=='cod'){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('COD order placed: $orderId')));}else{await _startRazorpayPayment(orderId.toString(),addressData['phone'].toString());}
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Checkout failed: $e')));}
    finally{for(final c in [label,name,phone,line1,line2,landmark,city,district,state,pin]){c.dispose();}}
  }
  Future<void> _startRazorpayPayment(String orderId, String phone) async {
    final user = Supabase.instance.client.auth.currentUser;
    final session = Supabase.instance.client.auth.currentSession;
    if (user == null || session == null) throw Exception('Sign in again before payment.');
    final response = await http.post(
      Uri.parse('$supabaseUrl/functions/v1/razorpay-payments/create-order'),
      headers: {
        'Authorization': 'Bearer ${session.accessToken}',
        'apikey': supabasePublishableKey,
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'order_id': orderId}),
    );
    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(payload['error']?.toString() ?? 'Could not start online payment.');
    }
    _razorpay.open({
      'key': payload['key_id'],
      'amount': payload['amount'],
      'currency': payload['currency'] ?? 'INR',
      'order_id': payload['razorpay_order_id'],
      'name': 'Workly Farm',
      'description': 'Farm marketplace order',
      'prefill': {'contact': phone, 'email': user.email ?? ''},
      'notes': {'workly_order_id': orderId},
      'theme': {'color': '#176B3A'},
    });
  }
  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return Scaffold(appBar: AppBar(title: const Text('My Cart')),
        body: const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Sign in to use your cart', subtitle: 'Your selected farm products will appear here.'));
    }
    return Scaffold(appBar: AppBar(title: const Text('My Cart')),
      body: FutureBuilder<List<Map<String, dynamic>>>(future: cartFuture, builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snap.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Cart unavailable', subtitle: 'Please try again later.');
        final rows = snap.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Your cart is empty', subtitle: 'Explore the marketplace and add products.');
        num total = 0;
        for (final row in rows) {
          final p = row['products'];
          if (p is Map) total += ((p['price'] as num?) ?? 0) * ((row['quantity'] as num?) ?? 0);
        }
        return Column(children: [
          Expanded(child: ListView.separated(
            padding: const EdgeInsets.all(16), itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final row = rows[i];
              final p = row['products'] is Map ? row['products'] as Map : <String, dynamic>{};
              final q = (row['quantity'] as num?) ?? 1;
              return Card(child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.grass)),
                title: Text(p['name']?.toString() ?? 'Farm product'),
                subtitle: Text('₹${p['price'] ?? 0} / ${p['unit'] ?? 'unit'}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(onPressed: () => _changeQuantity(row['id'].toString(), q - 1), icon: const Icon(Icons.remove_circle_outline)),
                  Center(child: Text(q.toString())),
                  IconButton(onPressed: () => _changeQuantity(row['id'].toString(), q + 1), icon: const Icon(Icons.add_circle_outline)),
                ]),
              ));
            },
          )),
          SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Subtotal'), Text('₹${total.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            ])),
            FilledButton(onPressed: _checkout, child: const Text('Checkout')),
          ]))),
        ]);
      }),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onAdd});
  final FarmProduct product;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.surface,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFE9ECE7))),
    clipBehavior: Clip.antiAlias,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Container(
        width: double.infinity, color: const Color(0xFFEFF5EC),
        child: product.imageUrl == null
            ? Center(child: Text(product.emoji, style: const TextStyle(fontSize: 58)))
            : Image.network(product.imageUrl!, fit: BoxFit.cover, width: double.infinity,
                errorBuilder: (_, __, ___) => Center(child: Text(product.emoji, style: const TextStyle(fontSize: 58)))),
      )),
      Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(product.tag, style: const TextStyle(color: Color(0xFF39834C), fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('₹${product.price} / ${product.unit}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton.tonal(
            onPressed: onAdd, child: const Text('Add to cart'),
          )),
        ],
      )),
    ]),
  );
}

class _AuthSheet extends StatefulWidget {
  const _AuthSheet();

  @override
  State<_AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends State<_AuthSheet> {
  final email = TextEditingController();
  final password = TextEditingController();
  final fullName = TextEditingController();
  bool registering = false;
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    fullName.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (email.text.trim().isEmpty || password.text.length < 6 ||
        (registering && fullName.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid details. Password must be at least 6 characters.')),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (registering) {
        final response = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {'full_name': fullName.text.trim()},
        );
        if (mounted) {
          final message = response.session == null
              ? 'Account created. Check your email to confirm, then sign in.'
              : 'Account created successfully.';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
          Navigator.pop(context);
        }
      } else {
        await auth.signInWithPassword(email: email.text.trim(), password: password.text);
        if (mounted) Navigator.pop(context);
      }
    } on AuthException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign-in failed: $error')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
    child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(registering ? 'Create your account' : 'Welcome to Workly Farm',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        const Text('Sign in to manage your cart and orders.'),
        const SizedBox(height: 18),
        if (registering) TextField(controller: fullName, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
        if (registering) const SizedBox(height: 12),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password (min 6 characters)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : submit,
          child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(registering ? 'Create account' : 'Sign in'),
        ),
        TextButton(
          onPressed: busy ? null : () => setState(() => registering = !registering),
          child: Text(registering ? 'Already have an account? Sign in' : 'New to Workly Farm? Create account'),
        ),
      ],
    )),
  );
}

Future<void> _createReturnRequest(BuildContext context, String orderId) async {
  final reason = TextEditingController();
  final details = TextEditingController();
  try {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Request a return'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
        TextField(controller: details, decoration: const InputDecoration(labelText: 'Details (optional)'), maxLines: 3),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit request')),
      ],
    ));
    if (confirmed != true) return;
    if (reason.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a return reason.')));
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    await Supabase.instance.client.from('return_requests').insert({
      'order_id': orderId, 'customer_id': user.id,
      'reason': reason.text.trim(), 'description': details.text.trim(),
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Return request submitted.')));
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Return request failed: $e')));
  } finally {
    reason.dispose();
    details.dispose();
  }
}

class _OrdersPage extends StatelessWidget {
  const _OrdersPage();

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'Your orders', subtitle: 'Sign in to view your purchases.');
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Supabase.instance.client.from('orders').select('id,status,subtotal,created_at,payment_status,payment_method,seller_order_fulfillments(status,seller_profiles(store_name)),delivery_assignments(id,status,proof_note,delivery_partner_profiles(full_name,phone)),return_requests(id,status),shiprocket_shipments(id,awb_code,courier_name,tracking_url,current_status,etd)').order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Orders unavailable', subtitle: 'Please try again later.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'No orders yet', subtitle: 'Your purchases will appear here.');
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            return Card(child: ListTile(
              title: Text('Order #${row['id'].toString().substring(0, 8)}'),
              subtitle: Builder(builder: (context) {
                final parts = row['seller_order_fulfillments'] is List ? row['seller_order_fulfillments'] as List : <dynamic>[];
                final sellerStatus = parts.map((entry) {
                  final item = entry is Map ? entry : <String, dynamic>{};
                  final store = item['seller_profiles'] is Map ? item['seller_profiles'] as Map : <String, dynamic>{};
                  return '${store['store_name'] ?? 'Seller'}: ${item['status'] ?? 'pending'}';
                }).join(' • ');
                final delivery = row['delivery_assignments'] is List ? row['delivery_assignments'] as List : <dynamic>[];
                final assignment = delivery.isNotEmpty && delivery.first is Map ? delivery.first as Map : null;
                final partner = assignment?['delivery_partner_profiles'] is Map ? assignment!['delivery_partner_profiles'] as Map : <String, dynamic>{};
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(sellerStatus.isEmpty ? row['status'].toString() : sellerStatus),
                  Text('Order tracking',style:TextStyle(fontWeight:FontWeight.w800,color:Theme.of(context).colorScheme.primary)),
                  Text('Order status: ${row['status'].toString().replaceAll('_',' ')}'),
                  if ((row['shiprocket_shipments'] as List? ?? []).isNotEmpty)
                    Builder(builder: (context) {
                      final shipment = (row['shiprocket_shipments'] as List).first as Map;
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const SizedBox(height: 8),
                        Text('Shiprocket • ${shipment['courier_name'] ?? 'Courier pending'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('AWB: ${shipment['awb_code'] ?? 'Being assigned'}'),
                        Text('Status: ${shipment['current_status'] ?? 'Shipment created'}'),
                        if (shipment['etd'] != null) Text('Expected delivery: ${shipment['etd']}'),
                        TextButton.icon(
                          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
                            builder: (_) => _ShiprocketTrackingPage(orderId: row['id'].toString()),
                          )),
                          icon: const Icon(Icons.local_shipping_outlined),
                          label: const Text('Track order'),
                        ),
                      ]);
                    })
                  else
                    TextButton.icon(
                      onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Shiprocket shipment will appear after the seller/admin creates it.')),
                      ),
                      icon: const Icon(Icons.local_shipping_outlined),
                      label: const Text('Tracking not available yet'),
                    ),
                  if (assignment != null) Text('Delivery: ${assignment['status'].toString().replaceAll('_',' ')} • ${partner['full_name'] ?? 'Partner'}'),
                  if (assignment != null) StreamBuilder<List<Map<String, dynamic>>>(
                    stream: Supabase.instance.client.from('delivery_location_updates')
                      .stream(primaryKey: ['id']).eq('assignment_id', assignment['id'].toString())
                      .order('recorded_at', ascending: false),
                    builder: (context, locationSnapshot) {
                      final locations = locationSnapshot.data ?? [];
                      if (locations.isEmpty) return const Text('Live location waiting for delivery partner…');
                      final point = locations.first;
                      final lat = (point['latitude'] as num).toDouble();
                      final lng = (point['longitude'] as num).toDouble();
                      return Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text('Live GPS: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'),
                        TextButton(onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'), mode: LaunchMode.externalApplication), child: const Text('Open map')),
                      ]);
                    },
                  ),
                ]);
              }),
              trailing: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('₹${row['subtotal']}'),
                if (row['status'] == 'delivered' && (row['return_requests'] as List? ?? []).isEmpty)
                  TextButton(onPressed: () => _createReturnRequest(context, row['id'].toString()), child: const Text('Return')),
                if ((row['return_requests'] as List? ?? []).isNotEmpty)
                  Text('Return: ${(row['return_requests'] as List).first['status']}', style: const TextStyle(fontSize: 11)),
              ]),
            ));
          },
        );
      },
    );
  }
}


class _ShiprocketTrackingPage extends StatelessWidget {
  const _ShiprocketTrackingPage({required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final db = Supabase.instance.client;
    return Scaffold(
      appBar: AppBar(title: const Text('Track Order')),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: db.from('shiprocket_shipments').select().eq('order_id', orderId).maybeSingle(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const Center(child: Text('Tracking details are not available yet.'));
          final shipment = snapshot.data;
          if (shipment == null) return const Center(child: Text('Shiprocket shipment has not been created yet.'));
          return FutureBuilder<List<Map<String, dynamic>>>(
            future: db.from('shiprocket_tracking_events').select().eq('shipment_id', shipment['id']).order('event_time'),
            builder: (context, eventsSnapshot) {
              final events = eventsSnapshot.data ?? [];
              final status = (shipment['current_status'] ?? 'Order received').toString();
              final steps = [
                ['Order received', 'The courier has received your shipment details.', Icons.inventory_2_outlined],
                ['Picked up', 'The courier has collected your parcel from the seller.', Icons.home_outlined],
                ['In transit', 'Your parcel is travelling between courier facilities.', Icons.local_shipping_outlined],
                ['Reached destination', 'Your parcel has reached your local delivery hub.', Icons.location_on_outlined],
                ['Out for delivery', 'A delivery partner is on the way to your address.', Icons.bolt],
                ['Delivered', 'The courier has marked your parcel as delivered.', Icons.check_circle_outline],
              ];
              int active = -1;
              final lower = status.toLowerCase();
              if (lower == 'delivered' || lower == 'successfully delivered' || lower == 'delivery completed') active = 5;
              else if (lower.contains('out for delivery')) active = 4;
              else if (lower.contains('destination') || lower.contains('reached')) active = 3;
              else if (lower.contains('transit') || lower == 'shipped' || lower.contains('dispatched')) active = 2;
              else if (lower.contains('pickup') || lower.contains('picked')) active = 1;
              else if (shipment['shipment_id'] != null) active = 0;
              return ListView(padding: const EdgeInsets.all(20), children: [
                Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(shipment['courier_name']?.toString() ?? 'Shiprocket courier', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  Text('AWB: ${shipment['awb_code'] ?? 'Pending'}'),
                  Text('Current status: $status'),
                  if (shipment['tracking_url'] != null)
                    TextButton.icon(onPressed: () => launchUrl(Uri.parse(shipment['tracking_url'].toString()), mode: LaunchMode.externalApplication), icon: const Icon(Icons.open_in_new), label: const Text('Open Shiprocket tracking')),
                ]))),
                const SizedBox(height: 16),
                const Text('Order status guide', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                ...List.generate(steps.length, (i) {
                  final step = steps[i];
                  final done = i <= active;
                  return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 54, child: Column(children: [
                      CircleAvatar(radius: 22, backgroundColor: done ? const Color(0xFFDDF4E8) : Theme.of(context).colorScheme.surfaceContainerHighest,
                        child: Icon(step[2] as IconData, color: done ? const Color(0xFF16834A) : Theme.of(context).colorScheme.onSurfaceVariant)),
                      if (i != steps.length - 1) Expanded(child: Container(width: 2, color: done ? const Color(0xFF65B98A) : Theme.of(context).dividerColor)),
                    ])),
                    const SizedBox(width: 12),
                    Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 24, top: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(step[0] as String, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(step[1] as String, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ]))),
                  ]));
                }),
                if (events.isNotEmpty) ...[
                  const Divider(),
                  const Text('Courier updates', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ...events.map((event) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.radio_button_checked),
                    title: Text(event['status']?.toString() ?? 'Update'),
                    subtitle: Text([event['location'], event['remarks'], event['event_time']].where((v) => v != null && v.toString().isNotEmpty).join(' • ')),
                  )),
                ],
              ]);
            },
          );
        },
      ),
    );
  }
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.onSignIn});
  final VoidCallback onSignIn;
  @override Widget build(BuildContext context) {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null)return Scaffold(appBar:AppBar(title:const Text('More')),body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const CircleAvatar(radius:34,child:Icon(Icons.person_outline,size:36)),const SizedBox(height:12),
      const Text('Welcome to WORKLY FARM',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
      const SizedBox(height:8),const Text('Sign in to view your profile, orders and seller tools.',textAlign:TextAlign.center),
      const SizedBox(height:18),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:onSignIn,icon:const Icon(Icons.login),label:const Text('Sign in / Register'))),
    ]))));
    return _MoreAccountHub(user:user);
  }
}
class _MoreAccountHub extends StatefulWidget {
  const _MoreAccountHub({required this.user});
  final User user;
  @override State<_MoreAccountHub> createState()=>_MoreAccountHubState();
}
class _MoreAccountHubState extends State<_MoreAccountHub>{
  Map<String,dynamic>? profile;bool loading=true;
  @override void initState(){super.initState();_load();}
  Future<void> _load()async{try{profile=await Supabase.instance.client.from('profiles').select('full_name,phone,role').eq('id',widget.user.id).maybeSingle();}catch(_){}if(mounted)setState(()=>loading=false);}
  Future<void> _openProfile()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _ProfileDetailsPage()));await _load();}
  Widget _option(IconData icon,String label,VoidCallback tap)=>Card(margin:const EdgeInsets.only(bottom:9),clipBehavior:Clip.antiAlias,child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:4),leading:Icon(icon,color:Theme.of(context).colorScheme.primary),title:Text(label,style:const TextStyle(fontWeight:FontWeight.w700)),trailing:const Icon(Icons.chevron_right),onTap:tap));
  @override Widget build(BuildContext context){
    final name=(profile?['full_name']??widget.user.userMetadata?['full_name']??'').toString();
    final avatar=(widget.user.userMetadata?['avatar_url']??widget.user.userMetadata?['picture'])?.toString();
    final isOwner=widget.user.email?.toLowerCase()=='gohilvishal7600@gmail.com'&&profile?['role']=='admin';
    return Scaffold(appBar:AppBar(title:const Text('More')),body:ListView(padding:const EdgeInsets.all(16),children:[
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
        CircleAvatar(radius:29,backgroundImage:avatar!=null?NetworkImage(avatar):null,child:avatar==null?const Icon(Icons.person,size:30):null),
        const SizedBox(width:13),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(loading?'Loading profile…':(name.isEmpty?'Your profile':name),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:3),Text(widget.user.email??'',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
        ])),
      ]))),
      const SizedBox(height:12),
      _option(Icons.person_outline,'View / Edit profile',_openProfile),
      _option(Icons.location_on_outlined,'Manage Addresses',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CustomerAddressesPage()))),
      _option(Icons.receipt_long_outlined,'My orders',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _OrdersPage()))),
      _option(Icons.storefront_outlined,'Sell on WORKLY FARM',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SellerPortalPage()))),
      _option(Icons.delivery_dining,'Join as Delivery Partner',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const DeliveryPartnerPage()))),
      if(isOwner)...[
        _option(Icons.admin_panel_settings_outlined,'Admin moderation',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const FarmAdminPage()))),
        Card(
          margin:const EdgeInsets.only(bottom:9),
          child:ExpansionTile(
            leading:Icon(Icons.local_shipping_outlined,color:Theme.of(context).colorScheme.primary),
            title:const Text('Dispatch management',style:TextStyle(fontWeight:FontWeight.w700)),
            children:[SizedBox(height:620,child:FarmDispatchAdminPage(embedded:true))],
          ),
        ),
      ],
      const SizedBox(height:8),SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:()=>Supabase.instance.client.auth.signOut(),icon:const Icon(Icons.logout),label:const Text('Sign out'))),
    ]));
  }
}
class _ProfileDetailsPage extends StatefulWidget {
  const _ProfileDetailsPage();
  @override State<_ProfileDetailsPage> createState()=>_ProfileDetailsPageState();
}
class _ProfileDetailsPageState extends State<_ProfileDetailsPage>{
  final name=TextEditingController(),phone=TextEditingController();bool loading=true,saving=false,editing=false;String? error;
  @override void initState(){super.initState();_load();}
  @override void dispose(){name.dispose();phone.dispose();super.dispose();}
  Future<void> _load()async{try{final user=Supabase.instance.client.auth.currentUser;if(user==null)throw Exception('Sign in required.');final row=await Supabase.instance.client.from('profiles').select('full_name,phone').eq('id',user.id).maybeSingle();name.text=(row?['full_name']??user.userMetadata?['full_name']??'').toString();phone.text=(row?['phone']??'').toString();}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
  Widget _profileValue(String label,String value)=>Padding(padding:const EdgeInsets.only(bottom:14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
    const SizedBox(height:4),Text(value.isEmpty?'Not added':value,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w600)),
  ]));
  Future<void> _save()async{final user=Supabase.instance.client.auth.currentUser;if(user==null)return;setState(()=>saving=true);try{await Supabase.instance.client.from('profiles').update({'full_name':name.text.trim(),'phone':phone.text.trim(),'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',user.id);if(!mounted)return;ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Profile updated successfully.')));Navigator.pop(context);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Profile update failed: $e')));}finally{if(mounted)setState(()=>saving=false);}}
  @override Widget build(BuildContext context){final user=Supabase.instance.client.auth.currentUser;return Scaffold(appBar:AppBar(title:const Text('Profile details')),body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(18),children:[
    Center(child:CircleAvatar(radius:42,child:Text((name.text.isEmpty?(user?.email??'U').substring(0,1):name.text.substring(0,1)).toUpperCase(),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w800)))),
    const SizedBox(height:18),Text('Email',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),const SizedBox(height:5),Text(user?.email??'—',style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700)),
    const SizedBox(height:18),
    if(!editing)...[
      _profileValue('Full name',name.text),
      _profileValue('Phone number',phone.text.isEmpty?'Not added':phone.text),
      const SizedBox(height:20),
      SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()=>setState(()=>editing=true),icon:const Icon(Icons.edit_outlined),label:const Text('Edit profile'))),
    ]else...[
      TextField(controller:name,decoration:const InputDecoration(labelText:'Full name',border:OutlineInputBorder())),
      const SizedBox(height:12),
      TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'Phone number',border:OutlineInputBorder())),
      if(error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(error!,style:const TextStyle(color:Colors.red))),
      const SizedBox(height:20),
      Row(children:[
        Expanded(child:OutlinedButton(onPressed:saving?null:()=>setState(()=>editing=false),child:const Text('Cancel'))),
        const SizedBox(width:10),
        Expanded(child:FilledButton.icon(onPressed:saving||error!=null?null:_save,icon:const Icon(Icons.save_outlined),label:Text(saving?'Saving…':'Save changes'))),
      ]),
    ],
  ]));}
}
class CategoryProductsPage extends StatelessWidget {
  const CategoryProductsPage({super.key,required this.category,required this.products,required this.onAdd});
  final String category;final List<FarmProduct> products;final Future<void> Function(FarmProduct) onAdd;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(category)),body:products.isEmpty?const Center(child:Text('No products in this category yet.')):GridView.builder(
    padding:const EdgeInsets.all(16),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:.70),itemCount:products.length,
    itemBuilder:(context,index){final p=products[index];return Card(clipBehavior:Clip.antiAlias,child:InkWell(
      onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>onAdd(p)))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:Container(width:double.infinity,color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,child:p.imageUrl==null?Text(p.emoji,style:const TextStyle(fontSize:48)):Image.network(p.imageUrl!,fit:BoxFit.cover,width:double.infinity,errorBuilder:(_,__,___)=>Text(p.emoji,style:const TextStyle(fontSize:48))))),
        Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(p.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
          if(p.sellerName!=null||p.sellerLogoUrl!=null)Padding(padding:const EdgeInsets.only(top:4,bottom:3),child:Row(children:[
            CircleAvatar(radius:9,backgroundImage:(p.sellerLogoUrl?.isNotEmpty??false)?NetworkImage(p.sellerLogoUrl!):null,child:(p.sellerLogoUrl?.isNotEmpty??false)?null:const Icon(Icons.storefront,size:11)),
            const SizedBox(width:5),Expanded(child:Text(p.sellerName??'Seller',maxLines:1,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.bodySmall)),
          ])),
          const SizedBox(height:4),
          Text('₹${p.discountPercent>0?(p.price*(1-p.discountPercent/100)).toStringAsFixed(2):p.price} / ${p.unit}',style:const TextStyle(fontWeight:FontWeight.w900,color:Color(0xFF176B3A))),
          const SizedBox(height:6),SizedBox(width:double.infinity,height:32,child:OutlinedButton(onPressed:()=>onAdd(p),child:const Text('Add to cart',style:TextStyle(fontSize:10)))),
        ])),
      ]),
    ));},
  ));
}

class _EmptyPage extends StatelessWidget {
  const _EmptyPage({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 54, color: const Color(0xFF176B3A)),
        const SizedBox(height: 14),
        Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    ),
  );
}


class _CustomerAddressesPage extends StatefulWidget {
  const _CustomerAddressesPage();
  @override State<_CustomerAddressesPage> createState()=>_CustomerAddressesPageState();
}
class _CustomerAddressesPageState extends State<_CustomerAddressesPage>{
  final db=Supabase.instance.client; bool loading=true; List<Map<String,dynamic>> rows=[];
  @override void initState(){super.initState();load();}
  Future<void> load()async{try{final u=db.auth.currentUser!;final r=await db.from('customer_addresses').select('*').eq('user_id',u.id).order('is_default',ascending:false).order('created_at',ascending:false);if(mounted)setState(()=>rows=List<Map<String,dynamic>>.from(r));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Address load failed: $e')));}finally{if(mounted)setState(()=>loading=false);}}
  Future<void> edit([Map<String,dynamic>? row])async{
    final label=TextEditingController(text:row?['label']?.toString()??'Home'),name=TextEditingController(text:row?['recipient_name']?.toString()??''),phone=TextEditingController(text:row?['phone']?.toString()??''),a1=TextEditingController(text:row?['address_line1']?.toString()??''),a2=TextEditingController(text:row?['address_line2']?.toString()??''),land=TextEditingController(text:row?['landmark']?.toString()??''),city=TextEditingController(text:row?['city']?.toString()??''),dist=TextEditingController(text:row?['district']?.toString()??''),state=TextEditingController(text:row?['state']?.toString()??''),pin=TextEditingController(text:row?['pincode']?.toString()??'');
    bool def=row?['is_default']==true||rows.isEmpty;
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(row == null ? 'Add address' : 'Edit address'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final field in [
                      ('Label (Home / Work)', label),
                      ('Full name', name),
                      ('Mobile number', phone),
                      ('House / street / village', a1),
                      ('Area / address line 2', a2),
                      ('Landmark', land),
                      ('City', city),
                      ('District', dist),
                      ('State', state),
                      ('6-digit PIN code', pin),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          controller: field.$2,
                          keyboardType: field.$1.contains('Mobile') || field.$1.contains('PIN')
                              ? TextInputType.phone
                              : TextInputType.text,
                          decoration: InputDecoration(
                            labelText: field.$1,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                    CheckboxListTile(
                      value: def,
                      onChanged: (value) => setDialogState(() => def = value ?? false),
                      title: const Text('Make default address'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty ||
                      !RegExp(r'^[6-9][0-9]{9}
      for(final e in [('Label (Home / Work)',label),('Full name',name),('Mobile number',phone),('House / street / village',a1),('Area / address line 2',a2),('Landmark',land),('City',city),('District',dist),('State',state),('6-digit PIN code',pin)])Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:e.$2,keyboardType:e.$1.contains('Mobile')||e.$1.contains('PIN')?TextInputType.phone:TextInputType.text,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
      CheckboxListTile(value:def,onChanged:(v)=>setD(()=>def=v??false),title:const Text('Make default address'),contentPadding:EdgeInsets.zero),
    ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:(){if(name.text.trim().isEmpty||!RegExp(r'^[6-9][0-9]{9}$').hasMatch(phone.text.trim())||a1.text.trim().isEmpty||city.text.trim().isEmpty||state.text.trim().isEmpty||!RegExp(r'^[0-9]{6}$').hasMatch(pin.text.trim())){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Please enter valid contact and complete address.')));return;}Navigator.pop(ctx,true);},child:const Text('Save'))]})));
      if(ok!=true)return;final u=db.auth.currentUser!;if(def)await db.from('customer_addresses').update({'is_default':false}).eq('user_id',u.id);
      final data={'label':label.text.trim().isEmpty?'Home':label.text.trim(),'recipient_name':name.text.trim(),'phone':phone.text.trim(),'address_line1':a1.text.trim(),'address_line2':a2.text.trim(),'landmark':land.text.trim(),'city':city.text.trim(),'district':dist.text.trim(),'state':state.text.trim(),'pincode':pin.text.trim(),'is_default':def,'updated_at':DateTime.now().toIso8601String()};
      if(row==null){await db.from('customer_addresses').insert({...data,'user_id':u.id});}else{await db.from('customer_addresses').update(data).eq('id',row['id']).eq('user_id',u.id);}
      await load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Address save failed: $e')));}
    finally{for(final c in [label,name,phone,a1,a2,land,city,dist,state,pin]){c.dispose();}}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Manage Addresses'),actions:[IconButton(onPressed:()=>edit(),icon:const Icon(Icons.add_location_alt_outlined))]),body:loading?const Center(child:CircularProgressIndicator()):rows.isEmpty?Center(child:FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add delivery address'))):ListView(padding:const EdgeInsets.all(16),children:[
    for(final r in rows)Card(child:ListTile(isThreeLine:true,leading:Icon(r['is_default']==true?Icons.home:Icons.location_on_outlined),title:Row(children:[Expanded(child:Text(r['label']?.toString()??'Address',style:const TextStyle(fontWeight:FontWeight.w800))),if(r['is_default']==true)const Chip(label:Text('Default'))]),subtitle:Text('${r['recipient_name']} • ${r['phone']}\n${r['address_line1']}, ${r['city']}, ${r['state']} - ${r['pincode']}'),trailing:PopupMenuButton<String>(onSelected:(v)async{if(v=='edit'){await edit(r);}else if(v=='default'){await db.from('customer_addresses').update({'is_default':false}).eq('user_id',db.auth.currentUser!.id);await db.from('customer_addresses').update({'is_default':true}).eq('id',r['id']);await load();}else if(v=='delete'){await db.from('customer_addresses').delete().eq('id',r['id']);await load();}},itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('Edit')),PopupMenuItem(value:'default',child:Text('Set default')),PopupMenuItem(value:'delete',child:Text('Delete'))]))),
    const SizedBox(height:10),FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add another address')),
  ]));
}
).hasMatch(phone.text.trim()) ||
                      a1.text.trim().isEmpty ||
                      city.text.trim().isEmpty ||
                      state.text.trim().isEmpty ||
                      !RegExp(r'^[0-9]{6}
      for(final e in [('Label (Home / Work)',label),('Full name',name),('Mobile number',phone),('House / street / village',a1),('Area / address line 2',a2),('Landmark',land),('City',city),('District',dist),('State',state),('6-digit PIN code',pin)])Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:e.$2,keyboardType:e.$1.contains('Mobile')||e.$1.contains('PIN')?TextInputType.phone:TextInputType.text,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
      CheckboxListTile(value:def,onChanged:(v)=>setD(()=>def=v??false),title:const Text('Make default address'),contentPadding:EdgeInsets.zero),
    ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:(){if(name.text.trim().isEmpty||!RegExp(r'^[6-9][0-9]{9}$').hasMatch(phone.text.trim())||a1.text.trim().isEmpty||city.text.trim().isEmpty||state.text.trim().isEmpty||!RegExp(r'^[0-9]{6}$').hasMatch(pin.text.trim())){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Please enter valid contact and complete address.')));return;}Navigator.pop(ctx,true);},child:const Text('Save'))]})));
      if(ok!=true)return;final u=db.auth.currentUser!;if(def)await db.from('customer_addresses').update({'is_default':false}).eq('user_id',u.id);
      final data={'label':label.text.trim().isEmpty?'Home':label.text.trim(),'recipient_name':name.text.trim(),'phone':phone.text.trim(),'address_line1':a1.text.trim(),'address_line2':a2.text.trim(),'landmark':land.text.trim(),'city':city.text.trim(),'district':dist.text.trim(),'state':state.text.trim(),'pincode':pin.text.trim(),'is_default':def,'updated_at':DateTime.now().toIso8601String()};
      if(row==null){await db.from('customer_addresses').insert({...data,'user_id':u.id});}else{await db.from('customer_addresses').update(data).eq('id',row['id']).eq('user_id',u.id);}
      await load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Address save failed: $e')));}
    finally{for(final c in [label,name,phone,a1,a2,land,city,dist,state,pin]){c.dispose();}}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Manage Addresses'),actions:[IconButton(onPressed:()=>edit(),icon:const Icon(Icons.add_location_alt_outlined))]),body:loading?const Center(child:CircularProgressIndicator()):rows.isEmpty?Center(child:FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add delivery address'))):ListView(padding:const EdgeInsets.all(16),children:[
    for(final r in rows)Card(child:ListTile(isThreeLine:true,leading:Icon(r['is_default']==true?Icons.home:Icons.location_on_outlined),title:Row(children:[Expanded(child:Text(r['label']?.toString()??'Address',style:const TextStyle(fontWeight:FontWeight.w800))),if(r['is_default']==true)const Chip(label:Text('Default'))]),subtitle:Text('${r['recipient_name']} • ${r['phone']}\n${r['address_line1']}, ${r['city']}, ${r['state']} - ${r['pincode']}'),trailing:PopupMenuButton<String>(onSelected:(v)async{if(v=='edit'){await edit(r);}else if(v=='default'){await db.from('customer_addresses').update({'is_default':false}).eq('user_id',db.auth.currentUser!.id);await db.from('customer_addresses').update({'is_default':true}).eq('id',r['id']);await load();}else if(v=='delete'){await db.from('customer_addresses').delete().eq('id',r['id']);await load();}},itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('Edit')),PopupMenuItem(value:'default',child:Text('Set default')),PopupMenuItem(value:'delete',child:Text('Delete'))]))),
    const SizedBox(height:10),FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add another address')),
  ]));
}
).hasMatch(pin.text.trim())) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(content: Text('Please enter valid contact and complete address.')),
                    );
                    return;
                  }
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
      for(final e in [('Label (Home / Work)',label),('Full name',name),('Mobile number',phone),('House / street / village',a1),('Area / address line 2',a2),('Landmark',land),('City',city),('District',dist),('State',state),('6-digit PIN code',pin)])Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:e.$2,keyboardType:e.$1.contains('Mobile')||e.$1.contains('PIN')?TextInputType.phone:TextInputType.text,decoration:InputDecoration(labelText:e.$1,border:const OutlineInputBorder()))),
      CheckboxListTile(value:def,onChanged:(v)=>setD(()=>def=v??false),title:const Text('Make default address'),contentPadding:EdgeInsets.zero),
    ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:(){if(name.text.trim().isEmpty||!RegExp(r'^[6-9][0-9]{9}$').hasMatch(phone.text.trim())||a1.text.trim().isEmpty||city.text.trim().isEmpty||state.text.trim().isEmpty||!RegExp(r'^[0-9]{6}$').hasMatch(pin.text.trim())){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Please enter valid contact and complete address.')));return;}Navigator.pop(ctx,true);},child:const Text('Save'))]})));
      if(ok!=true)return;final u=db.auth.currentUser!;if(def)await db.from('customer_addresses').update({'is_default':false}).eq('user_id',u.id);
      final data={'label':label.text.trim().isEmpty?'Home':label.text.trim(),'recipient_name':name.text.trim(),'phone':phone.text.trim(),'address_line1':a1.text.trim(),'address_line2':a2.text.trim(),'landmark':land.text.trim(),'city':city.text.trim(),'district':dist.text.trim(),'state':state.text.trim(),'pincode':pin.text.trim(),'is_default':def,'updated_at':DateTime.now().toIso8601String()};
      if(row==null){await db.from('customer_addresses').insert({...data,'user_id':u.id});}else{await db.from('customer_addresses').update(data).eq('id',row['id']).eq('user_id',u.id);}
      await load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Address save failed: $e')));}
    finally{for(final c in [label,name,phone,a1,a2,land,city,dist,state,pin]){c.dispose();}}
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Manage Addresses'),actions:[IconButton(onPressed:()=>edit(),icon:const Icon(Icons.add_location_alt_outlined))]),body:loading?const Center(child:CircularProgressIndicator()):rows.isEmpty?Center(child:FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add delivery address'))):ListView(padding:const EdgeInsets.all(16),children:[
    for(final r in rows)Card(child:ListTile(isThreeLine:true,leading:Icon(r['is_default']==true?Icons.home:Icons.location_on_outlined),title:Row(children:[Expanded(child:Text(r['label']?.toString()??'Address',style:const TextStyle(fontWeight:FontWeight.w800))),if(r['is_default']==true)const Chip(label:Text('Default'))]),subtitle:Text('${r['recipient_name']} • ${r['phone']}\n${r['address_line1']}, ${r['city']}, ${r['state']} - ${r['pincode']}'),trailing:PopupMenuButton<String>(onSelected:(v)async{if(v=='edit'){await edit(r);}else if(v=='default'){await db.from('customer_addresses').update({'is_default':false}).eq('user_id',db.auth.currentUser!.id);await db.from('customer_addresses').update({'is_default':true}).eq('id',r['id']);await load();}else if(v=='delete'){await db.from('customer_addresses').delete().eq('id',r['id']);await load();}},itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:Text('Edit')),PopupMenuItem(value:'default',child:Text('Set default')),PopupMenuItem(value:'delete',child:Text('Delete'))]))),
    const SizedBox(height:10),FilledButton.icon(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add another address')),
  ]));
}
