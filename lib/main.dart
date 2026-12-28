import 'package:flutter/material.dart';
import 'package:country_picker/country_picker.dart';
import 'shiprocket_customer_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'dart:convert';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'seller_portal.dart';
import 'seller_levels.dart';
import 'customer_levels.dart';
import 'admin_payment_events.dart';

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
        title: 'Workly Mart',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.system,
        theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.light), scaffoldBackgroundColor: const Color(0xFFF7F8F5), appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF7F8F5), elevation: 0)),
        darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.dark), scaffoldBackgroundColor: const Color(0xFF101512), appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF101512), elevation: 0), cardColor: const Color(0xFF1B241E)),
        home: const RevosHomePage(),
    );
  }
}


final ValueNotifier<int> _wishlistCount=ValueNotifier<int>(0);
Future<void> _refreshWishlistCount() async {
  final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
  if(user==null){_wishlistCount.value=0;return;}
  try{
    final rows=await Supabase.instance.client.from('product_favorites').select('product_id').eq('user_id',user.id);
    _wishlistCount.value=rows.length;
  }catch(_){}
}
class _WishlistHeaderButton extends StatefulWidget{
 const _WishlistHeaderButton({super.key});
 @override State<_WishlistHeaderButton> createState()=>_WishlistHeaderButtonState();
}
class _WishlistHeaderButtonState extends State<_WishlistHeaderButton>{
 @override void initState(){super.initState();_refreshWishlistCount();}
 Future<void> _open()async{
  await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SavedProductsPage()));
  await _refreshWishlistCount();
 }
 @override Widget build(BuildContext context)=>ValueListenableBuilder<int>(
  valueListenable:_wishlistCount,builder:(context,count,_)=>IconButton(
   tooltip:'Wishlist',onPressed:_open,
   icon:Stack(clipBehavior:Clip.none,children:[
    const Icon(Icons.favorite_border),
    if(count>0)Positioned(right:-9,top:-7,child:Container(
     constraints:const BoxConstraints(minWidth:17,minHeight:17),
     padding:const EdgeInsets.symmetric(horizontal:4,vertical:1),
     decoration:const BoxDecoration(color:Colors.red,shape:BoxShape.circle),
     alignment:Alignment.center,
     child:Text(count>99?'99+':count.toString(),style:const TextStyle(color:Colors.white,fontSize:9,fontWeight:FontWeight.w800)),
    )),
   ]),
  ),
 );
}

class RevosHomePage extends StatefulWidget {
  const RevosHomePage({super.key});
  @override State<RevosHomePage> createState()=>_RevosHomePageState();
}
class _RevosHomePageState extends State<RevosHomePage>{
  int tab=0;String category='All',query='';bool loading=false;List<FarmProduct> products=[];List<Map<String,dynamic>> categoryRows=[];
  @override void initState(){
    super.initState();
    _load();
  }
  Future<void> _load()async{
    if(!mounted)return;
    setState(()=>loading=true);
    final prefs=await SharedPreferences.getInstance();
    // Render the last real server snapshot immediately when offline or while refreshing.
    final cachedProducts=prefs.getString('workly_mart_products_v1');
    final cachedCategories=prefs.getString('workly_mart_categories_v1');
    if(cachedProducts!=null){
      try{final decoded=jsonDecode(cachedProducts) as List;products=decoded.map((e)=>FarmProduct.fromMap(Map<String,dynamic>.from(e))).toList();}catch(_){ }
    }
    if(cachedCategories!=null){
      try{categoryRows=List<Map<String,dynamic>>.from((jsonDecode(cachedCategories) as List).map((e)=>Map<String,dynamic>.from(e)));}catch(_){ }
    }
    if(mounted)setState((){});
    if(!supabaseConfigured){if(mounted)setState(()=>loading=false);return;}
    try{
      final db=Supabase.instance.client;
      final rows=await db.from('products').select('id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name,district,logo_url),product_reviews(rating)').eq('status','active').gt('available_quantity',0).order('created_at',ascending:false);
      final cats=await db.from('categories').select('id,name,image_url').eq('is_active',true).order('sort_order');
      final freshProducts=rows.map((r)=>FarmProduct.fromMap(r)).toList()..sort(_compareProductRatings);
      final freshCategories=List<Map<String,dynamic>>.from(cats);
      await prefs.setString('workly_mart_products_v1',jsonEncode(freshProducts.map((p)=>p.toCacheMap()).toList()));
      await prefs.setString('workly_mart_categories_v1',jsonEncode(freshCategories));
      if(mounted)setState(()=>products=freshProducts);
      if(mounted)setState(()=>categoryRows=freshCategories);
    }catch(_){
      // Keep the last real cached catalogue; never substitute demo/fake listings.
      if(mounted&&products.isEmpty)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No Saved Products Available Offline. Connect To The Internet To Refresh.')));
    }finally{if(mounted)setState(()=>loading=false);}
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
    final list=products.where((p)=>(category=='All'||p.category==category)&&p.name.toLowerCase().contains(query.toLowerCase())).toList()..sort(_compareProductRatings);
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      body:SafeArea(child:IndexedStack(index:tab,children:[_home(list),_categories(),_OrdersPage(),_AccountPage(onSignIn:_auth,onOrdersTap:()=>setState(()=>tab=2))])),
      bottomNavigationBar:NavigationBar(backgroundColor:Theme.of(context).colorScheme.surface,selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const[
        NavigationDestination(icon:Icon(Icons.storefront_outlined),selectedIcon:Icon(Icons.storefront),label:'Home'),
        NavigationDestination(icon:Icon(Icons.grid_view_rounded),label:'Categories'),
        NavigationDestination(icon:Icon(Icons.receipt_long_outlined),label:'Orders'),
        NavigationDestination(icon:Icon(Icons.menu,size:27),label:'More')]));
  }
  Widget _home(List<FarmProduct> list)=>RefreshIndicator(onRefresh:_load,child:CustomScrollView(slivers:[
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,8,18,14),child:Row(children:[
      SizedBox(
        width:72,height:72,
        child:Image.network(
          'https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/Workly%20Mart/file_00000000ec1092118e98f969c668e53f.png',
          fit:BoxFit.contain,
          errorBuilder:(_,__,___)=>const Icon(Icons.shopping_bag_outlined,color:Color(0xFF176B3A),size:38),
        ),
      ),
      const SizedBox(width:10),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        Text('Workly Mart',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
          style:TextStyle(color:Theme.of(context).colorScheme.onSurface,fontSize:19,fontWeight:FontWeight.w800,letterSpacing:.1)),
        Text('Everything Store',maxLines:1,overflow:TextOverflow.ellipsis,
          style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:11,fontWeight:FontWeight.w500)),
      ])),
      const _WishlistHeaderButton(),
      IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CartPage())),icon:const Icon(Icons.shopping_bag_outlined)),
      ]))),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:InkWell(
      borderRadius:BorderRadius.circular(16),
      onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SearchProductsPage(products:products,onAdd:_add))),
      child:Container(height:52,padding:const EdgeInsets.symmetric(horizontal:15),decoration:BoxDecoration(
        color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(16),
        border:Border.all(color:Theme.of(context).dividerColor)),
        child:Row(children:[Icon(Icons.search,color:Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width:10),Expanded(child:Text('Search Products, Brands And Categories',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
            style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:14))),]))))),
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
      return GestureDetector(onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>CategoryProductsPage(category:cat,products:(products.where((p)=>p.category.toLowerCase()==cat.toLowerCase()).toList()..sort(_compareProductRatings)),onAdd:_add))),child:SizedBox(width:68,child:Column(children:[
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
                  child: Stack(children: [
                    Positioned.fill(child: Container(
                      width: double.infinity,
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: p.imageUrl == null
                        ? Text(p.emoji, style: const TextStyle(fontSize: 52))
                        : Image.network(p.imageUrl!, width:double.infinity, height:double.infinity, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Text(p.emoji, style: const TextStyle(fontSize: 52))),
                    )),
                    Positioned(top: 3, right: 3, child: _ProductFavoriteButton(product: p)),
                  ]),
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
                    _ProductPriceBlock(product:p,compact:true),
                    const SizedBox(height: 6),
                    _ProductRatingInline(product:p),
                  ]),
                ),
              ]),
            ),
          );
        }, childCount: list.length),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: .62,
        ),
      ),
    ),
    SliverToBoxAdapter(child: list.isEmpty ? const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No matching products found'))) : const SizedBox.shrink()),
  ]));
  Widget _categories()=>Scaffold(
    backgroundColor:Theme.of(context).scaffoldBackgroundColor,
    appBar:AppBar(title:const Text('Categories',style:TextStyle(fontWeight:FontWeight.w900))),
    body:categoryRows.isEmpty
      ?const Center(child:Text('No active categories yet'))
      :GridView.builder(
        padding:const EdgeInsets.fromLTRB(16,12,16,28),
        gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount:2,crossAxisSpacing:14,mainAxisSpacing:14,childAspectRatio:.88,
        ),
        itemCount:categoryRows.length,
        itemBuilder:(context,index){
          final c=categoryRows[index]['name'].toString();
          final colors=Theme.of(context).colorScheme;
          return Material(
            color:colors.surface,
            borderRadius:BorderRadius.circular(22),
            clipBehavior:Clip.antiAlias,
            child:InkWell(
              onTap:()=>Navigator.push(context,MaterialPageRoute<void>(
                builder:(_)=>CategoryProductsPage(
                  category:c,
                  products:(products.where((p)=>p.category.toLowerCase()==c.toLowerCase()).toList()..sort(_compareProductRatings)),
                  onAdd:_add,
                ),
              )),
              child:Container(
                decoration:BoxDecoration(
                  borderRadius:BorderRadius.circular(22),
                  border:Border.all(color:colors.outlineVariant.withOpacity(.72)),
                  gradient:LinearGradient(
                    begin:Alignment.topLeft,end:Alignment.bottomRight,
                    colors:[colors.surface,colors.primaryContainer.withOpacity(.22)],
                  ),
                ),
                padding:const EdgeInsets.all(13),
                child:Column(
                  children:[
                    Expanded(
                      child:Container(
                        width:double.infinity,
                        decoration:BoxDecoration(
                          color:colors.primaryContainer.withOpacity(.34),
                          borderRadius:BorderRadius.circular(17),
                        ),
                        alignment:Alignment.center,
                        child:(categoryRows[index]['image_url']?.toString().isNotEmpty??false)
                          ? ClipRRect(borderRadius:BorderRadius.circular(17),child:Image.network(categoryRows[index]['image_url'].toString(),width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Text(_emojiFor(c),style:const TextStyle(fontSize:58))))
                          : Text(_emojiFor(c),style:const TextStyle(fontSize:58)),
                      ),
                    ),
                    const SizedBox(height:14),
                    Center(
                      child:Text(c,textAlign:TextAlign.center,maxLines:2,
                        overflow:TextOverflow.ellipsis,
                        style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
                    ),
                    const SizedBox(height:7),
                  ],
                ),
              ),
            ),
          );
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
      .select('products(id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name,district,logo_url),product_reviews(rating))')
      .eq('user_id',user.id).order('created_at',ascending:false);
    return rows.map((r)=>r['products']).whereType<Map<String,dynamic>>()
      .map((r)=>FarmProduct.fromMap(r)).where((p)=>(p.availableQuantity??0)>0).toList();
  }
  Future<void> _add(FarmProduct p)async{
    final user=Supabase.instance.client.auth.currentUser;
    if(user==null||p.id==null)return;
    try{
      await Supabase.instance.client.from('cart_items').upsert({'user_id':user.id,'product_id':p.id,'quantity':1},onConflict:'user_id,product_id');
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Added To Cart')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cart Update Failed: '+e.toString())));}
  }
  @override Widget build(BuildContext context){
    if(!supabaseConfigured||Supabase.instance.client.auth.currentUser==null){
      return Scaffold(appBar:AppBar(title:const Text('Wishlist')),
        body:const _EmptyPage(icon:Icons.favorite_border,title:'Sign In To View Wishlist',subtitle:'Your Saved Products Will Appear Here.'));
    }
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      appBar:AppBar(title:const Text('Wishlist',style:TextStyle(fontWeight:FontWeight.w900)),
        actions:[IconButton(onPressed:()=>setState(()=>saved=_load()),icon:const Icon(Icons.refresh))]),
      body:FutureBuilder<List<FarmProduct>>(future:saved,builder:(context,snapshot){
        if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(snapshot.hasError)return Center(child:Text('Wishlist Unavailable: '+snapshot.error.toString()));
        final products=snapshot.data??[];
        if(products.isEmpty)return const _EmptyPage(icon:Icons.favorite_border,title:'Your Wishlist Is Empty',subtitle:'Save Products You Love And Find Them Here.');
        return GridView.builder(padding:const EdgeInsets.fromLTRB(16,14,16,24),itemCount:products.length,
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:.62),
          itemBuilder:(context,index){
            final p=products[index];
            return Stack(children:[
              Positioned.fill(child:_MarketplaceProductCard(product:p,
                onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>_add(p)))))),
              Positioned(right:3,top:3,child:_ProductFavoriteButton(product:p,onChanged:(){
                if(mounted)setState(()=>saved=_load());
                 _refreshWishlistCount();
              })),
            ]);
          });
      }));
  }
}

class ProductMediaGallery extends StatefulWidget {
  const ProductMediaGallery({super.key,required this.images,required this.videoUrl,required this.placeholder});
  final List<String> images; final String? videoUrl; final String placeholder;
  @override State<ProductMediaGallery> createState()=>_ProductMediaGalleryState();
}
class _ProductMediaGalleryState extends State<ProductMediaGallery>{
  final PageController controller=PageController(); int page=0;
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final total=widget.images.length+(widget.videoUrl?.isNotEmpty==true?1:0);
    if(total==0)return Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,child:Text(widget.placeholder,style:const TextStyle(fontSize:100)));
    return Stack(fit:StackFit.expand,children:[
      PageView.builder(controller:controller,itemCount:total,onPageChanged:(v)=>setState(()=>page=v),itemBuilder:(context,index){
        if(index<widget.images.length)return Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:Image.network(widget.images[index],fit:BoxFit.contain,width:double.infinity,errorBuilder:(_,__,___)=>Center(child:Text(widget.placeholder,style:const TextStyle(fontSize:72)))));
        return _ProductVideoPlayer(url:widget.videoUrl!);
      }),
      if(total>1)Positioned(bottom:12,left:0,right:0,child:Row(mainAxisAlignment:MainAxisAlignment.center,children:List.generate(total,(i)=>Container(width:7,height:7,margin:const EdgeInsets.symmetric(horizontal:3),decoration:BoxDecoration(shape:BoxShape.circle,color:i==page?Colors.white:Colors.white54))))),
      if(total>1)Positioned(top:12,right:12,child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:5),decoration:BoxDecoration(color:Colors.black54,borderRadius:BorderRadius.circular(20)),child:Text('${page+1}/$total',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700))))
    ]);
  }
}
class _ProductVideoPlayer extends StatefulWidget{const _ProductVideoPlayer({required this.url});final String url;@override State<_ProductVideoPlayer> createState()=>_ProductVideoPlayerState();}
class _ProductVideoPlayerState extends State<_ProductVideoPlayer>{
 late final VideoPlayerController player=VideoPlayerController.networkUrl(Uri.parse(widget.url));
 @override void initState(){super.initState();player.initialize().then((_){if(mounted)setState((){});});}
 @override void dispose(){player.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Container(color:Colors.black,child:player.value.isInitialized?Stack(alignment:Alignment.center,children:[AspectRatio(aspectRatio:player.value.aspectRatio,child:VideoPlayer(player)),IconButton(onPressed:(){setState(()=>player.value.isPlaying?player.pause():player.play());},icon:Icon(player.value.isPlaying?Icons.pause_circle:Icons.play_circle,color:Colors.white,size:58))]):const Center(child:CircularProgressIndicator()));
}

class _ProductRatingBreakdown extends StatelessWidget{
 const _ProductRatingBreakdown({required this.reviews});final List<Map<String,dynamic>> reviews;
 @override Widget build(BuildContext context){
  final counts=List<int>.filled(5,0);for(final r in reviews){final n=(r['rating'] as num?)?.toInt()??0;if(n>0&&n<6)counts[n-1]++;}
  final avg=reviews.isEmpty?0.0:reviews.fold<double>(0,(v,r)=>v+((r['rating'] as num?)?.toDouble()??0))/reviews.length;
  return Padding(padding:const EdgeInsets.symmetric(vertical:14),child:Row(children:[
   SizedBox(width:116,child:Column(children:[Text(avg.toStringAsFixed(1),style:const TextStyle(fontSize:54,fontWeight:FontWeight.w800,height:1.05)),Row(mainAxisAlignment:MainAxisAlignment.center,children:List.generate(5,(i)=>Icon(i<avg.floor()?Icons.star:((avg-i)>=.5?Icons.star_half:Icons.star_border),size:18,color:const Color(0xFFFFC247)))),Text('${reviews.length} Reviews')])),
   const SizedBox(width:16),Expanded(child:Column(children:List.generate(5,(i){final star=5-i;return Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[SizedBox(width:13,child:Text('$star')),const Icon(Icons.star_rounded,size:14,color:Color(0xFFFFC247)),const SizedBox(width:8),Expanded(child:ClipRRect(borderRadius:BorderRadius.circular(20),child:LinearProgressIndicator(value:reviews.isEmpty?0:counts[star-1]/reviews.length,minHeight:10,backgroundColor:Theme.of(context).colorScheme.surfaceContainerHighest,color:const Color(0xFFAAC8FF))))]));}))),
  ]));
 }
}
class ProductDetailsPage extends StatefulWidget {
  const ProductDetailsPage({super.key,required this.product,required this.onAdd});
  final FarmProduct product;
  final Future<void> Function() onAdd;
  @override State<ProductDetailsPage> createState()=>_ProductDetailsPageState();
}
class _ProductDetailsPageState extends State<ProductDetailsPage>{
  bool favorite=false,loading=true;
  List<Map<String,dynamic>> reviews=[];
  List<Map<String,dynamic>> productOrders=[];
  @override void initState(){super.initState();_load();}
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
      await _refreshWishlistCount();
    }catch(e){if(mounted){setState(()=>favorite=!next);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not update favourites: $e')));}}
  }
  @override Widget build(BuildContext context){
    final p=widget.product;
    final avg=reviews.isEmpty?0.0:reviews.map((r)=>(r['rating'] as num).toDouble()).reduce((a,b)=>a+b)/reviews.length;
    final unitPrice=p.discountPercent>0?p.price*(1-p.discountPercent/100):p.price;
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,appBar:AppBar(title:const Text('Product details'),actions:[
      IconButton(onPressed:_toggleFavorite,icon:Icon(favorite?Icons.favorite:Icons.favorite_border,color:favorite?Colors.red:null))
    ]),body:ListView(padding:const EdgeInsets.only(bottom:18),children:[
      AspectRatio(aspectRatio:1,child:ProductMediaGallery(images:p.imageUrls.isNotEmpty?p.imageUrls:(p.imageUrl==null?const <String>[]:[p.imageUrl!]),videoUrl:p.videoUrl,placeholder:p.emoji)),
      Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(p.category.toUpperCase(),style:const TextStyle(color:Color(0xFF43834C),fontSize:11,fontWeight:FontWeight.w800,letterSpacing:1)),
        const SizedBox(height:6),Text(p.name,style:const TextStyle(fontSize:23,fontWeight:FontWeight.w900)),
        const SizedBox(height:8),
        _ProductPriceBlock(product:p,compact:false),
        const SizedBox(height:8),Row(children:[
          const Icon(Icons.star_rounded,color:Color(0xFFFFB300),size:19),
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
        if(p.sellerId!=null) Padding(padding:const EdgeInsets.only(top:10),child:SellerLevelInlineCard(sellerId:p.sellerId!,storeName:p.sellerName,logoUrl:p.sellerLogoUrl)),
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
        const Divider(height:32),
        Row(children:[const Expanded(child:Text('Customer Reviews',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900))),Text('${reviews.length} Reviews',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant))]),
        if(loading)const Padding(padding:EdgeInsets.all(16),child:Center(child:CircularProgressIndicator())),
        if(!loading) _ProductRatingBreakdown(reviews:reviews),
        ...reviews.map((r)=>ListTile(contentPadding:EdgeInsets.zero,leading:const CircleAvatar(child:Icon(Icons.person_outline)),title:const Text('Verified Customer'),subtitle:Text(r['review_text']?.toString()??''),trailing:Text('★ '+r['rating'].toString(),style:const TextStyle(fontWeight:FontWeight.w900,color:Color(0xFFB77900))))),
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


class SearchProductsPage extends StatefulWidget {
  const SearchProductsPage({super.key, required this.products, required this.onAdd});
  final List<FarmProduct> products;
  final Future<void> Function(FarmProduct) onAdd;
  @override State<SearchProductsPage> createState()=>_SearchProductsPageState();
}
class _SearchProductsPageState extends State<SearchProductsPage> with WidgetsBindingObserver {
  final controller=TextEditingController();
  final focusNode=FocusNode();
  Timer? debounce;
  List<FarmProduct> results=[];
  List<String> suggestions=[];
  bool loading=false;
  bool _keyboardVisible=false;
  bool _searchSubmitted=false;
  String query='';

  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)focusNode.requestFocus();});
  }
  @override void didChangeMetrics(){
    WidgetsBinding.instance.addPostFrameCallback((_){
      if(!mounted)return;
      final visible=MediaQuery.of(context).viewInsets.bottom>0;
      if(mounted)setState(()=>_keyboardVisible=visible);
    });
  }
  void _onChanged(){
    query=controller.text.trim();
    _searchSubmitted=false;
    debounce?.cancel();
    if(query.isEmpty){setState((){results=[];suggestions=[];loading=false;});return;}
    debounce=Timer(const Duration(milliseconds:280),_search);
  }
  Future<void> _search() async {
    final term=query;
    if(term.isEmpty)return;
    setState(()=>loading=true);
    try{
      if(supabaseConfigured){
        final safe=term.replaceAll('%','').replaceAll(',',' ').trim();
        final rows=await Supabase.instance.client.from('products')
          .select('id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name,district,logo_url)')
          .eq('status','active').gt('available_quantity',0)
          .or('name.ilike.%$safe%,description.ilike.%$safe%').order('created_at',ascending:false).limit(60);
        final found=rows.map((r)=>FarmProduct.fromMap(r)).toList()..sort(_compareProductRatings);
        final names=<String>{};
        for(final p in found){if(p.name.toLowerCase().contains(term.toLowerCase()))names.add(p.name);}
        if(mounted&&term==query)setState((){results=found;suggestions=names.take(8).toList();});
      }else{
        final found=widget.products.where((p)=>p.name.toLowerCase().contains(term.toLowerCase())||
          p.category.toLowerCase().contains(term.toLowerCase())||(p.description??'').toLowerCase().contains(term.toLowerCase())).toList()..sort(_compareProductRatings);
        if(mounted&&term==query)setState((){results=found;suggestions=found.map((p)=>p.name).toSet().take(8).toList();});
      }
    }catch(_){
      final found=widget.products.where((p)=>p.name.toLowerCase().contains(term.toLowerCase())||
        p.category.toLowerCase().contains(term.toLowerCase())||(p.description??'').toLowerCase().contains(term.toLowerCase())).toList();
      if(mounted&&term==query)setState((){results=found;suggestions=found.map((p)=>p.name).toSet().take(8).toList();});
    }finally{if(mounted&&term==query)setState(()=>loading=false);}
  }
  void _choose(String value){
    _searchSubmitted=true;
    controller.value=TextEditingValue(text:value,selection:TextSelection.collapsed(offset:value.length));
    FocusScope.of(context).unfocus();
    _search();
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    debounce?.cancel();controller.dispose();focusNode.dispose();super.dispose();
  }
  @override Widget build(BuildContext context){
    final showSuggestions=_keyboardVisible&&!_searchSubmitted&&query.isNotEmpty&&suggestions.isNotEmpty;
    final colors=Theme.of(context).colorScheme;
    return Scaffold(body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(12,8,12,12),child:TextField(
        controller:controller,focusNode:focusNode,textInputAction:TextInputAction.search,
        onSubmitted:(value){query=value.trim();_searchSubmitted=true;_search();FocusScope.of(context).unfocus();},
        decoration:InputDecoration(
          hintText:'Search Products, Brands And Categories',
          prefixIcon:const Icon(Icons.search),
          suffixIcon:Row(mainAxisSize:MainAxisSize.min,children:[
            const _WishlistHeaderButton(),
            IconButton(tooltip:'Cart',onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CartPage())),icon:const Icon(Icons.shopping_bag_outlined)),
          ]),
          filled:true,fillColor:colors.surface,
          contentPadding:const EdgeInsets.symmetric(vertical:13),
          border:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:BorderSide(color:colors.outlineVariant)),
          enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(16),borderSide:BorderSide(color:colors.outlineVariant)),
        ),
      )),
      if(showSuggestions)...[
        for(final suggestion in suggestions)ListTile(dense:true,leading:const Icon(Icons.search),
          title:Text(suggestion,maxLines:1,overflow:TextOverflow.ellipsis),
          trailing:const Icon(Icons.north_west,size:17),onTap:()=>_choose(suggestion)),
        const Divider(height:1),
      ],
      if(query.isEmpty)const Expanded(child:SizedBox.shrink()),
      if(query.isNotEmpty)Expanded(child:loading&&results.isEmpty?const Center(child:CircularProgressIndicator()):
        results.isEmpty?const Center(child:Text('No Products Found')):
        GridView.builder(padding:const EdgeInsets.fromLTRB(16,0,16,20),itemCount:results.length,
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,mainAxisSpacing:12,crossAxisSpacing:12,childAspectRatio:.70),
          itemBuilder:(context,index){
            final p=results[index];
            return _MarketplaceProductCard(product:p,onTap:()=>Navigator.push(context,MaterialPageRoute<void>(
              builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>widget.onAdd(p)))));
          })),
    ])));
  }
}

String _formatProductPrice(num value) {
  final whole=value.roundToDouble()==value.toDouble();
  return whole?'₹${value.toStringAsFixed(0)}':'₹${value.toStringAsFixed(2)}';
}

class _ProductPriceBlock extends StatelessWidget {
  const _ProductPriceBlock({required this.product,required this.compact});
  final FarmProduct product;
  final bool compact;
  @override Widget build(BuildContext context) {
    final discount=product.discountPercent.clamp(0,100);
    final finalPrice=product.price*(1-discount/100);
    final saved=product.price-finalPrice;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
      Wrap(crossAxisAlignment:WrapCrossAlignment.center,spacing:6,runSpacing:2,children:[
        Text('${_formatProductPrice(finalPrice)} / ${product.unit}',
          style:TextStyle(fontSize:compact?13:21,fontWeight:FontWeight.w900,color:const Color(0xFF176B3A))),
        if(discount>0)Text(_formatProductPrice(product.price),
          style:TextStyle(fontSize:compact?10:13,color:Theme.of(context).colorScheme.onSurfaceVariant,
            decoration:TextDecoration.lineThrough)),
        if(discount>0)Container(padding:const EdgeInsets.symmetric(horizontal:5,vertical:2),
          decoration:BoxDecoration(color:const Color(0xFFE8F5E9),borderRadius:BorderRadius.circular(5)),
          child:Text('${discount.toStringAsFixed(0)}% OFF',
            style:TextStyle(fontSize:compact?9:11,fontWeight:FontWeight.w900,color:const Color(0xFF18743A)))),
      ]),
      if(discount>0)Text('You Save ${_formatProductPrice(saved)}',
        style:TextStyle(fontSize:compact?9:12,fontWeight:FontWeight.w700,color:const Color(0xFF218044))),
    ]);
  }
}

class _ProductCartButton extends StatefulWidget {
  const _ProductCartButton({required this.product});
  final FarmProduct product;
  @override State<_ProductCartButton> createState()=>_ProductCartButtonState();
}
class _ProductCartButtonState extends State<_ProductCartButton> {
  int quantity=0;
  bool loading=true,busy=false;
  @override void initState(){super.initState();_load();}
  @override void didUpdateWidget(covariant _ProductCartButton oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.product.id!=widget.product.id){quantity=0;loading=true;_load();}
  }
  Future<void> _load() async {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null||widget.product.id==null){if(mounted)setState(()=>loading=false);return;}
    try{
      final row=await Supabase.instance.client.from('cart_items').select('quantity')
        .eq('user_id',user.id).eq('product_id',widget.product.id!).maybeSingle();
      if(mounted)setState(()=>quantity=(row?['quantity'] as num?)?.toInt()??0);
    }catch(_){}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> _change(int delta) async {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Sign In To Add Products To Cart.')));return;}
    if(widget.product.id==null||busy)return;
    setState(()=>busy=true);
    try{
      final db=Supabase.instance.client;
      final next=quantity+delta;
      if(quantity==0&&next>0){
        await db.from('cart_items').upsert({'user_id':user.id,'product_id':widget.product.id,'quantity':1},onConflict:'user_id,product_id');
      }else if(next<=0){
        await db.from('cart_items').delete().eq('user_id',user.id).eq('product_id',widget.product.id!);
      }else{
        await db.from('cart_items').update({'quantity':next}).eq('user_id',user.id).eq('product_id',widget.product.id!);
      }
      if(mounted)setState(()=>quantity=next<0?0:next);
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cart Update Failed: $e')));
    }finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context){
    if(loading)return const SizedBox(height:32,child:Center(child:SizedBox(width:14,height:14,child:CircularProgressIndicator(strokeWidth:2))));
    if(quantity==0)return SizedBox(width:double.infinity,height:32,child:OutlinedButton(
      onPressed:busy?null:()=>_change(1),
      style:OutlinedButton.styleFrom(foregroundColor:const Color(0xFF176B3A),side:const BorderSide(color:Color(0xFFB7D3B8)),padding:EdgeInsets.zero),
      child:Text(busy?'Adding...':'Add To Cart',style:const TextStyle(fontSize:10,fontWeight:FontWeight.w800))));
    return SizedBox(height:32,child:Row(children:[
      Expanded(child:IconButton(onPressed:busy?null:()=>_change(-1),visualDensity:VisualDensity.compact,padding:EdgeInsets.zero,
        icon:const Icon(Icons.remove_circle_outline,size:20))),
      Text(quantity.toString(),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w900)),
      Expanded(child:IconButton(onPressed:busy?null:()=>_change(1),visualDensity:VisualDensity.compact,padding:EdgeInsets.zero,
        icon:const Icon(Icons.add_circle_outline,size:20))),
    ]));
  }
}

class _ProductFavoriteButton extends StatefulWidget {
  const _ProductFavoriteButton({required this.product,this.onChanged});
  final FarmProduct product;
  final VoidCallback? onChanged;
  @override State<_ProductFavoriteButton> createState()=>_ProductFavoriteButtonState();
}

class _ProductFavoriteButtonState extends State<_ProductFavoriteButton> {
  bool favorite=false,loading=true,saving=false;
  @override void initState(){super.initState();_load();}
  Future<void> _load() async {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null||widget.product.id==null){if(mounted)setState(()=>loading=false);return;}
    try{
      final row=await Supabase.instance.client.from('product_favorites').select('product_id')
        .eq('user_id',user.id).eq('product_id',widget.product.id!).maybeSingle();
      if(mounted)setState(()=>favorite=row!=null);
    }catch(_){}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> _toggle() async {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Sign In To Save Products To Wishlist.')));
      return;
    }
    if(widget.product.id==null||saving)return;
    final next=!favorite;
    setState(()=>saving=true);
    try{
      final db=Supabase.instance.client;
      if(next){
        await db.from('product_favorites').upsert({'user_id':user.id,'product_id':widget.product.id},onConflict:'user_id,product_id');
      }else{
        await db.from('product_favorites').delete().eq('user_id',user.id).eq('product_id',widget.product.id!);
      }
      if(mounted){
        setState(()=>favorite=next);
        await _refreshWishlistCount();
        widget.onChanged?.call();
      }
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Wishlist Update Failed: $e')));
    }finally{if(mounted)setState(()=>saving=false);}
  }
  @override Widget build(BuildContext context)=>IconButton(
    tooltip:favorite?'Remove From Wishlist':'Add To Wishlist',
    visualDensity:VisualDensity.compact,
    padding:const EdgeInsets.all(5),
    constraints:const BoxConstraints(minWidth:34,minHeight:34),
    onPressed:loading||saving?null:_toggle,
    icon:Icon(favorite?Icons.favorite:Icons.favorite_border,
      size:23,color:favorite?Colors.red:Colors.white,
      shadows:const [Shadow(color:Colors.black54,blurRadius:4,offset:Offset(0,1))]),
  );
}

class _MarketplaceProductCard extends StatelessWidget {
  const _MarketplaceProductCard({required this.product,required this.onTap});
  final FarmProduct product;
  final VoidCallback onTap;
  @override Widget build(BuildContext context){
    final colors=Theme.of(context).colorScheme;
    return InkWell(
      onTap:onTap,borderRadius:BorderRadius.circular(18),
      child:Container(clipBehavior:Clip.antiAlias,
        decoration:BoxDecoration(color:colors.surface,borderRadius:BorderRadius.circular(18),
          border:Border.all(color:Theme.of(context).dividerColor)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Stack(children:[
            Positioned.fill(child:Container(width:double.infinity,color:colors.surfaceContainerHighest,
              alignment:Alignment.center,
              child:product.imageUrl==null?Text(product.emoji,style:const TextStyle(fontSize:52)):
                Image.network(product.imageUrl!,width:double.infinity,height:double.infinity,fit:BoxFit.cover,
                  errorBuilder:(_,__,___)=>Text(product.emoji,style:const TextStyle(fontSize:52))))),
            Positioned(top:3,right:3,child:_ProductFavoriteButton(product:product)),
          ])),
          Padding(padding:const EdgeInsets.fromLTRB(10,9,10,10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(product.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),
            if(product.sellerName!=null||product.sellerLogoUrl!=null)...[
              const SizedBox(height:5),
              Row(children:[
                CircleAvatar(radius:10,backgroundColor:colors.surfaceContainerHighest,
                  backgroundImage:(product.sellerLogoUrl?.isNotEmpty??false)?NetworkImage(product.sellerLogoUrl!):null,
                  child:(product.sellerLogoUrl?.isNotEmpty??false)?null:const Icon(Icons.storefront,size:12)),
                const SizedBox(width:5),
                Expanded(child:Text(product.sellerName??'Seller',maxLines:1,overflow:TextOverflow.ellipsis,
                  style:TextStyle(fontSize:10,color:colors.onSurfaceVariant))),
              ]),
            ],
            const SizedBox(height:4),
            _ProductPriceBlock(product:product,compact:true),
            const SizedBox(height:6),
            _ProductRatingInline(product:product),
          ])),
        ]),
      ),
    );
  }
}

double? _averageReviewRating(dynamic raw) { if(raw is! List||raw.isEmpty)return null; final v=raw.whereType<Map>().map((r)=>(r['rating'] as num?)?.toDouble()).whereType<double>().toList();return v.isEmpty?null:v.reduce((a,b)=>a+b)/v.length; }
int _compareProductRatings(FarmProduct a,FarmProduct b){final r=b.ratingAverage.compareTo(a.ratingAverage);return r!=0?r:b.reviewCount.compareTo(a.reviewCount);}
class _ProductRatingInline extends StatelessWidget{
 const _ProductRatingInline({required this.product});final FarmProduct product;
 @override Widget build(BuildContext context)=>Row(children:[const Icon(Icons.star_rounded,color:Color(0xFFFFB300),size:15),const SizedBox(width:3),Text(product.reviewCount==0?'No Reviews':'${product.ratingAverage.toStringAsFixed(1)} · ${product.reviewCount}',style:TextStyle(fontSize:10,fontWeight:FontWeight.w700,color:Theme.of(context).colorScheme.onSurfaceVariant))]);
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
    this.imageUrls = const <String>[],
    this.videoUrl,
    this.description,
    this.availableQuantity,
    this.sellerName,
    this.sellerDistrict,
    this.sellerLogoUrl,
    this.ratingAverage = 0,
    this.reviewCount = 0,
  });

  final String? id;
  final String? sellerId;
  final num discountPercent;
  final String? imageUrl;
  final List<String> imageUrls;
  final String? videoUrl;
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
  final double ratingAverage;
  final int reviewCount;

  Map<String,dynamic> toCacheMap()=>{'id':id,'seller_id':sellerId,'discount_percent':discountPercent,'image_paths':imageUrls.isNotEmpty?imageUrls:(imageUrl==null?[]:[imageUrl]),'video_url':videoUrl,'name':name,'price':price,'unit':unit,'description':description,'available_quantity':availableQuantity,'categories':{'name':category},'seller_profiles':{'store_name':sellerName,'district':sellerDistrict,'logo_url':sellerLogoUrl},'rating_average':ratingAverage,'review_count':reviewCount};

  factory FarmProduct.fromMap(Map<String, dynamic> row) {
    final categoryName = (row['categories'] is Map)
        ? (row['categories']['name']?.toString() ?? 'Farm products')
        : 'Farm products';
    return FarmProduct(
      id: row['id']?.toString(),
      sellerId: row['seller_id']?.toString(),
      discountPercent: (row['discount_percent'] as num?) ?? 0,
      imageUrl: (row['image_paths'] is List && (row['image_paths'] as List).isNotEmpty) ? row['image_paths'][0]?.toString() : null,
      imageUrls: row['image_paths'] is List ? List<String>.from((row['image_paths'] as List).whereType<String>()) : const <String>[],
      videoUrl: row['video_url']?.toString(),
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
      ratingAverage: _averageReviewRating(row['product_reviews']) ?? (row['rating_average'] as num?)?.toDouble() ?? 0,
      reviewCount: row['product_reviews'] is List ? (row['product_reviews'] as List).length : ((row['review_count'] as num?)?.toInt() ?? 0),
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
  List<FarmProduct> products = [];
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
          .select('id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name,district,logo_url)')
          .eq('status', 'active')
          .gt('available_quantity', 0)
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
        _AccountPage(onSignIn: _showAuth, onOrdersTap: () => setState(() => tab = 2)),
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
  Future<void> _handlePaymentSuccess(PaymentSuccessResponse response) async {
    if (!mounted) return;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null || response.paymentId == null || response.orderId == null || response.signature == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Payment received by gateway. Verification is pending; do not pay again.'),
      ));
      _refresh();
      return;
    }
    try {
      final result = await http.post(
        Uri.parse('$supabaseUrl/functions/v1/razorpay-payments/verify-payment'),
        headers: {
          'Authorization': 'Bearer ${session.accessToken}',
          'apikey': supabasePublishableKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'razorpay_order_id': response.orderId,
          'razorpay_payment_id': response.paymentId,
          'razorpay_signature': response.signature,
        }),
      );
      final payload = jsonDecode(result.body) as Map<String, dynamic>;
      if (!mounted) return;
      if (result.statusCode >= 200 && result.statusCode < 300 && payload['verified'] == true) {
        final orderId = payload['order_id']?.toString();
        if (orderId != null && orderId.isNotEmpty) await _autoBookDelivery(orderId);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Payment Verified. Your Order Is Confirmed.'),
        ));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(payload['error']?.toString() ?? 'Payment verification is pending. Do not pay again.'),
        ));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Payment verification is pending. Do not pay again; your order will be reconciled.'),
        ));
      }
    }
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
        .select('id,quantity,products(name,price,unit,image_paths,categories(name))').order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
  Future<void> _autoBookDelivery(String orderId) async {
    try {
      final response = await Supabase.instance.client.functions.invoke('shiprocket-api', body: {
        'action': 'create_shipment',
        'order_id': orderId,
      });
      if (response.status < 200 || response.status >= 300) {
        final detail = response.data is Map ? (response.data as Map)['error'] : null;
        throw Exception(detail ?? 'Automatic Delivery Booking Is Pending');
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order Is Confirmed. Automatic Delivery Booking Needs Attention: $e')),
      );
    }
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
    final shippingRows=await db.from('cart_items')
      .select('quantity,products(name,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm)')
      .eq('user_id',user.id);
    final missingShipping=shippingRows.where((row){
      final product=row['products'] is Map ? Map<String,dynamic>.from(row['products'] as Map) : <String,dynamic>{};
      final values=['shipping_weight_kg','shipping_length_cm','shipping_breadth_cm','shipping_height_cm']
        .map((key)=>num.tryParse(product[key]?.toString()??'')??0).toList();
      return values.any((value)=>value<=0);
    }).toList();
    if(missingShipping.isNotEmpty){
      final names=missingShipping.map((row)=>(row['products'] is Map?(row['products'] as Map)['name']:'Product')?.toString()??'Product').toSet().join(', ');
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Delivery Details Missing For: $names. Please Ask The Seller To Update Product Shipping Details Before Checkout.')));
      return;
    }
    final rows=List<Map<String,dynamic>>.from(await db.from('customer_addresses').select('*').eq('user_id',user.id).order('is_default',ascending:false).order('created_at',ascending:false));
    String? selectedId=rows.isEmpty?null:rows.first['id'].toString(); bool adding=rows.isEmpty; bool makeDefault=rows.isEmpty; var paymentMethod='cod';
    final label=TextEditingController(text:'Home'),name=TextEditingController(),phone=TextEditingController(),line1=TextEditingController(),line2=TextEditingController(),landmark=TextEditingController(),city=TextEditingController(),district=TextEditingController(),state=TextEditingController(),pin=TextEditingController();
    String checkoutCountry='India',checkoutCountryCode='IN',checkoutPhoneCode='91';
    if(rows.isNotEmpty){
      final firstAddress=rows.first;
      checkoutCountry=(firstAddress['country_name']??'India').toString();
      checkoutCountryCode=(firstAddress['country_code']??'IN').toString();
      checkoutPhoneCode=(firstAddress['phone_country_code']??'91').toString();
      if(checkoutCountryCode!='IN')paymentMethod='razorpay';
    }
    final profile=await db.from('profiles').select('full_name,phone,avatar_url,customer_code').eq('id',user.id).maybeSingle(); name.text=(profile?['full_name']??'').toString(); phone.text=(profile?['phone']??'').toString();
    try{
      final result=await showDialog<Map<String,dynamic>>(context:context,barrierDismissible:false,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialogState)=>AlertDialog(
        title:const Text('Delivery address'),
        content:SizedBox(width:440,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          if(rows.isNotEmpty&&!adding)...[
            const Text('Choose a saved address',style:TextStyle(fontWeight:FontWeight.w800)),
            DropdownButtonFormField<String>(value:selectedId,isExpanded:true,decoration:const InputDecoration(labelText:'Saved address'),items:rows.map((r)=>DropdownMenuItem(value:r['id'].toString(),child:Text('${r['label']} • ${r['recipient_name']} • ${r['pincode']}',overflow:TextOverflow.ellipsis))).toList(),onChanged:(v)=>setDialogState(()=>{selectedId=v;final selected=rows.firstWhere((r)=>r['id'].toString()==v);checkoutCountry=(selected['country_name']??'India').toString();checkoutCountryCode=(selected['country_code']??'IN').toString();checkoutPhoneCode=(selected['phone_country_code']??'91').toString();if(checkoutCountryCode!='IN'&&paymentMethod=='cod')paymentMethod='razorpay';})),
            OutlinedButton.icon(onPressed:()=>setDialogState(()=>adding=true),icon:const Icon(Icons.add),label:const Text('Add another address')),
          ],
          if(adding)...[
            InkWell(onTap:()=>showCountryPicker(context:ctx,showPhoneCode:true,onSelect:(country)=>setDialogState((){checkoutCountry=country.name;checkoutCountryCode=country.countryCode;checkoutPhoneCode=country.phoneCode;})),child:InputDecorator(decoration:const InputDecoration(labelText:'Country / Region',border:OutlineInputBorder()),child:Row(children:[Expanded(child:Text(checkoutCountry)),Text('+ $checkoutPhoneCode'),const Icon(Icons.arrow_drop_down)]))),
            const SizedBox(height:10),
            if(rows.isNotEmpty)TextButton.icon(onPressed:()=>setDialogState(()=>adding=false),icon:const Icon(Icons.arrow_back),label:const Text('Choose saved address')),
            TextField(controller:label,decoration:const InputDecoration(labelText:'Address label (Home / Work)')),
            TextField(controller:name,decoration:const InputDecoration(labelText:'Full name')),
            TextField(controller:phone,keyboardType:TextInputType.phone,decoration:InputDecoration(labelText:'Mobile number (Without +$checkoutPhoneCode)')),
            TextField(controller:line1,decoration:const InputDecoration(labelText:'House / street / village')),
            TextField(controller:line2,decoration:const InputDecoration(labelText:'Area / address line 2 (optional)')),
            TextField(controller:landmark,decoration:const InputDecoration(labelText:'Landmark (optional)')),
            TextField(controller:city,decoration:const InputDecoration(labelText:'City')),
            TextField(controller:district,decoration:const InputDecoration(labelText:'District')),
            TextField(controller:state,decoration:const InputDecoration(labelText:'State')),
            TextField(controller:pin,keyboardType:TextInputType.text,decoration:const InputDecoration(labelText:'Postal / ZIP code')),
            CheckboxListTile(contentPadding:EdgeInsets.zero,value:makeDefault,onChanged:(v)=>setDialogState(()=>makeDefault=v??false),title:const Text('Save as default address')),
          ],
          const SizedBox(height:12),const Text('Payment method',style:TextStyle(fontWeight:FontWeight.w800)),
          if(checkoutCountryCode=='IN')RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'cod',groupValue:paymentMethod,onChanged:(v)=>setDialogState(()=>paymentMethod=v!),title:const Text('Cash on Delivery')),
          RadioListTile<String>(contentPadding:EdgeInsets.zero,value:'razorpay',groupValue:paymentMethod,onChanged:(v)=>setDialogState(()=>paymentMethod=v!),title:const Text('Online payment • UPI / Cards / Netbanking')),
        ]))),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
          FilledButton(onPressed:(){
            if(adding){
              final valid=name.text.trim().isNotEmpty&&RegExp(r'^[0-9]{6,15}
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
        final inserted=await db.from('customer_addresses').insert({'user_id':user.id,'label':label.text.trim().isEmpty?'Home':label.text.trim(),'recipient_name':name.text.trim(),'phone':phone.text.trim(),'address_line1':line1.text.trim(),'address_line2':line2.text.trim(),'landmark':landmark.text.trim(),'city':city.text.trim(),'district':district.text.trim(),'state':state.text.trim(),'pincode':pin.text.trim(),'country_name':checkoutCountry,'country_code':checkoutCountryCode,'phone_country_code':checkoutPhoneCode,'is_default':makeDefault}).select().single();
        addressData=Map<String,dynamic>.from(inserted);
      }else{addressData=rows.firstWhere((r)=>r['id'].toString()==result['id']);}
      final snapshot={'name':addressData['recipient_name'],'phone':addressData['phone'],'address':[addressData['address_line1'],addressData['address_line2'],addressData['landmark']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', '),'city':addressData['city'],'district':addressData['district']??addressData['city'],'state':addressData['state'],'pincode':addressData['pincode'],'country':addressData['country_name']??'India','country_code':addressData['country_code']??'IN','phone_country_code':addressData['phone_country_code']??'91'};
      final session=db.auth.currentSession;if(session==null)throw Exception('Sign in again before checking delivery rates.');
      final rateResponse=await http.post(Uri.parse('$supabaseUrl/functions/v1/shiprocket-rate-quote'),headers:{'Authorization':'Bearer ${session.accessToken}','apikey':supabasePublishableKey,'Content-Type':'application/json'},body:jsonEncode({'delivery_pincode':snapshot['pincode'],'delivery_country':snapshot['country_code'],'payment_method':result['payment']}));
      final rateBody=jsonDecode(rateResponse.body) as Map<String,dynamic>;
      if(rateResponse.statusCode<200||rateResponse.statusCode>=300)throw Exception(rateBody['error']?.toString()??'Could not calculate delivery charge.');
      final rates=rateBody['rates'] is List?rateBody['rates'] as List:[];
      final subtotal=rows.fold<double>(0,(sum,row){final p=row['products'] is Map?row['products'] as Map:{};return sum+(((p['price'] as num? ?? 0)*(row['quantity'] as num? ?? 0)).toDouble());});
      final accepted=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Free Delivery'),content:SizedBox(width:420,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        for(final item in rates)if(item is Map)Padding(padding:const EdgeInsets.only(bottom:9),child:Text('${item['store_name']??'Seller'} • Free Delivery',style:const TextStyle(fontSize:13))),
        const Divider(),Text('Items Subtotal: ₹${subtotal.toStringAsFixed(2)}'),
        const Text('Delivery Charge: FREE',style:TextStyle(fontWeight:FontWeight.w700)),
        const SizedBox(height:8),Text('You Pay: ₹${subtotal.toStringAsFixed(2)}',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),const Text('Delivery Charges Are Paid By The Seller.',style:TextStyle(fontSize:11)),
      ]))),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Confirm Order'))]));
      if(accepted!=true)return;
      final orderId=await db.rpc('place_order_from_cart_with_delivery',params:{'p_delivery_address':snapshot,'p_payment_method':result['payment'],'p_delivery_quote':rateBody});
      _refresh();
      if(result['payment']=='cod'){
        await _autoBookDelivery(orderId.toString());
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('COD Order Placed: $orderId')));
      }else{await _startRazorpayPayment(orderId.toString(),addressData['phone'].toString());}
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
      'name': 'Workly Mart',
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
        if (snap.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Cart unavailable', subtitle: 'Please Try Again Later.');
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
              return Card(elevation:0,clipBehavior:Clip.antiAlias,
                shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),
                  side:BorderSide(color:Theme.of(context).colorScheme.outlineVariant)),
                child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[
                  ClipRRect(borderRadius:BorderRadius.circular(12),child:SizedBox(width:88,height:92,
                    child:(p['image_paths'] is List&&(p['image_paths'] as List).isNotEmpty)
                      ?Image.network((p['image_paths'] as List).first.toString(),fit:BoxFit.cover,
                        errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,
                          child:const Icon(Icons.image_not_supported_outlined,size:30)))
                      :Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,
                        child:const Icon(Icons.shopping_bag_outlined,size:30)))),
                  const SizedBox(width:12),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text(p['name']?.toString()??'Product',maxLines:2,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(fontWeight:FontWeight.w800,fontSize:14)),
                    const SizedBox(height:5),
                    Text('₹${p['price']??0} / ${p['unit']??'unit'}',
                      style:const TextStyle(fontWeight:FontWeight.w900,color:Color(0xFF176B3A))),
                    const SizedBox(height:8),
                    Row(children:[
                      IconButton(visualDensity:VisualDensity.compact,onPressed:()=>_changeQuantity(row['id'].toString(),q-1),
                        icon:const Icon(Icons.remove_circle_outline)),
                      Text(q.toString(),style:const TextStyle(fontWeight:FontWeight.w800)),
                      IconButton(visualDensity:VisualDensity.compact,onPressed:()=>_changeQuantity(row['id'].toString(),q+1),
                        icon:const Icon(Icons.add_circle_outline)),
                    ]),
                  ])),
                ])));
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
        Text(registering ? 'Create your account' : 'Welcome to Workly Mart',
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
          child: Text(registering ? 'Already have an account? Sign in' : 'New to Workly Mart? Create account'),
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

Future<void> _createOrderRefundRequest(BuildContext context,String orderId) async {
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Request Refund'),content:TextField(controller:reason,maxLines:3,decoration:const InputDecoration(labelText:'Refund Reason',hintText:'Describe the issue')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;
  if(reason.text.trim().length<5)throw Exception('Enter a refund reason with at least 5 characters.');
  await Supabase.instance.client.rpc('request_order_refund',params:{'p_order_id':orderId,'p_reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Refund Request Submitted. Admin Review Is Pending.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Request Failed: $e')));}
 finally{reason.dispose();}
}

class _OrdersPage extends StatelessWidget {
  const _OrdersPage();

  String _title(dynamic value) => (value ?? 'Pending').toString().replaceAll('_', ' ')
      .split(' ').map((v) => v.isEmpty ? v : '${v[0].toUpperCase()}${v.substring(1)}').join(' ');

  String _date(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (d == null) return 'Date Not Available';
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${m[d.month-1]} ${d.year} • ${h}:${d.minute.toString().padLeft(2,'0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'Your Orders', subtitle: 'Sign In To View Your Purchases.');
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Supabase.instance.client.from('orders').select(
        'id,status,subtotal,delivery_fee,total_amount,created_at,payment_status,payment_method,delivery_address,'
        'order_items(id,product_id,seller_id,quantity,unit_price,products(id,name,unit,image_paths),seller_profiles(store_name)),'
        'seller_order_fulfillments(status,seller_profiles(store_name)),'
        'delivery_assignments(id,status,proof_note,delivery_partner_profiles(full_name,phone)),'
        'return_requests(id,status),order_refund_requests(id,status,requested_amount,created_at),customer_order_cancellation_requests(id,status),shiprocket_shipments(id,awb_code,courier_name,tracking_url,current_status,etd,delivered_at),shiprocket_returns(id,seller_id,awb_code,courier_name,status,current_status,tracking_url,return_reason)'
      ).order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Orders Unavailable', subtitle: 'Please Try Again Later.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'No Orders Yet', subtitle: 'Your Purchases Will Appear Here.');
        return ListView.separated(
          padding: const EdgeInsets.all(14), itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final row = rows[index];
            final items = row['order_items'] is List ? row['order_items'] as List : <dynamic>[];
            final first = items.isNotEmpty && items.first is Map ? items.first as Map : <String,dynamic>{};
            final product = first['products'] is Map ? first['products'] as Map : <String,dynamic>{};
            final paths = product['image_paths'];
            final image = paths is List && paths.isNotEmpty ? paths.first?.toString() : null;
            final shipments = row['shiprocket_shipments'] as List? ?? [];
            final delivery = row['delivery_assignments'] as List? ?? [];
            final tracking = shipments.isNotEmpty
              ? _title((shipments.first as Map)['current_status'] ?? 'Shipment Created')
              : delivery.isNotEmpty ? 'Delivery ${_title((delivery.first as Map)['status'])}' : 'Delivery Tracking Not Available Yet';
            return Card(clipBehavior: Clip.antiAlias, child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _OrderDetailsPage(order: row))),
              child: Padding(padding: const EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('Order #${row['id'].toString().substring(0,8)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Chip(label: Text(_title(row['status']), style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  ClipRRect(borderRadius: BorderRadius.circular(11), child: SizedBox(width: 88,height: 88, child: image == null || image.isEmpty
                    ? Container(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.agriculture_outlined,size:34))
                    : Image.network(image,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.image_not_supported_outlined))))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(product['name']?.toString() ?? (items.length > 1 ? '${items.length} Products' : 'Product'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800,fontSize:15)),
                    if (first.isNotEmpty) Text('Qty: ${first['quantity']} ${product['unit'] ?? ''}',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                    if (items.length > 1) Text('+ ${items.length-1} More Item(s)',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                    const SizedBox(height:5),
                    Text(_date(row['created_at']),style:TextStyle(fontSize:11,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                  ])),
                  Text('₹${((row['total_amount'] as num?)??(row['subtotal'] as num?)??0).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900)),
                ]),
                const SizedBox(height: 11), const Divider(height: 1), const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.local_shipping_outlined,size:18,color:Theme.of(context).colorScheme.primary),
                  const SizedBox(width:7), Expanded(child:Text(tracking,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant))),
                  Text('View Details',style:TextStyle(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w800,fontSize:12)),
                  Icon(Icons.chevron_right,color:Theme.of(context).colorScheme.primary,size:18),
                ]),
              ])),
            ));
          },
        );
      },
    );
  }
}

class _OrderItemReview extends StatefulWidget{
 const _OrderItemReview({required this.orderItem,required this.orderStatus});final Map<String,dynamic> orderItem;final String orderStatus;
 @override State<_OrderItemReview> createState()=>_OrderItemReviewState();
}
class _OrderItemReviewState extends State<_OrderItemReview>{
 final controller=TextEditingController();int rating=5;bool loading=true,saving=false,editing=false;Map<String,dynamic>? existing;
 @override void initState(){super.initState();_load();}@override void dispose(){controller.dispose();super.dispose();}
 Future<void> _load()async{final user=Supabase.instance.client.auth.currentUser;final id=widget.orderItem['id']?.toString();if(user==null||id==null||widget.orderStatus!='delivered'){if(mounted)setState(()=>loading=false);return;}
  try{final row=await Supabase.instance.client.from('product_reviews').select('id,rating,review_text').eq('order_item_id',id).eq('customer_id',user.id).maybeSingle();if(mounted)setState((){existing=row;if(row!=null){rating=(row['rating'] as num).toInt();controller.text=row['review_text']?.toString()??'';}loading=false;});}catch(_){if(mounted)setState(()=>loading=false);}}
 Future<void> _save()async{final user=Supabase.instance.client.auth.currentUser;final product=widget.orderItem['product_id']?.toString(),item=widget.orderItem['id']?.toString();if(user==null||product==null||item==null)return;if(controller.text.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Write A Short Review First.')));return;}setState(()=>saving=true);
  try{await Supabase.instance.client.from('product_reviews').upsert({'order_item_id':item,'product_id':product,'customer_id':user.id,'rating':rating,'review_text':controller.text.trim()},onConflict:'order_item_id');await _load();if(mounted){setState(()=>editing=false);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Review Saved.')));}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Review Could Not Be Saved: $e')));}finally{if(mounted)setState(()=>saving=false);}}
 @override Widget build(BuildContext context){final p=widget.orderItem['products'] is Map?widget.orderItem['products'] as Map:<String,dynamic>{};return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text(p['name']?.toString()??'Product',style:const TextStyle(fontWeight:FontWeight.w800)),
  if(loading)const LinearProgressIndicator() else if(existing!=null&&!editing)...[
   Row(children:[...List.generate(5,(i)=>Icon(i<rating?Icons.star:Icons.star_border,color:const Color(0xFFFFB300),size:19)),const SizedBox(width:8),const Text('Your Review')]),Text(controller.text),
   Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:()=>setState(()=>editing=true),icon:const Icon(Icons.edit_outlined,size:17),label:const Text('Edit Review'))),
  ]else...[
   const Text('Rate This Delivered Product'),Row(children:List.generate(5,(i)=>IconButton(onPressed:()=>setState(()=>rating=i+1),visualDensity:VisualDensity.compact,icon:Icon(i<rating?Icons.star:Icons.star_border,color:const Color(0xFFFFB300))))),
   TextField(controller:controller,maxLines:3,decoration:const InputDecoration(hintText:'Share Your Experience',border:OutlineInputBorder())),
   const SizedBox(height:8),SizedBox(width:double.infinity,child:FilledButton(onPressed:saving?null:_save,child:Text(saving?'Saving...':existing==null?'Submit Review':'Save Changes'))),
  ],
 ])));}
}
class _OrderDetailsPage extends StatelessWidget {
  const _OrderDetailsPage({required this.order});
  final Map<String,dynamic> order;

  String _title(dynamic v) => (v ?? 'Pending').toString().replaceAll('_',' ').split(' ')
      .map((x)=>x.isEmpty?x:'${x[0].toUpperCase()}${x.substring(1)}').join(' ');
  String _date(dynamic v) {
    final d=DateTime.tryParse(v?.toString()??'')?.toLocal();
    if(d==null)return 'Not Available';
    const m=['January','February','March','April','May','June','July','August','September','October','November','December'];
    final h=d.hour%12==0?12:d.hour%12;
    return '${d.day} ${m[d.month-1]} ${d.year} • ${h}:${d.minute.toString().padLeft(2,'0')} ${d.hour>=12?'PM':'AM'}';
  }
  Widget _section(BuildContext c,String title,Widget child)=>Card(child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(title,style:TextStyle(fontSize:16,fontWeight:FontWeight.w900,color:Theme.of(c).colorScheme.primary)),
    const SizedBox(height:12),child,
  ])));
  Widget _line(BuildContext c,String label,String value)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
    SizedBox(width:112,child:Text(label,style:TextStyle(fontSize:12,color:Theme.of(c).colorScheme.onSurfaceVariant))),
    Expanded(child:Text(value.isEmpty?'Not Available':value,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600))),
  ]));

  @override Widget build(BuildContext context) {
    final items=order['order_items'] is List?order['order_items'] as List:<dynamic>[];
    final address=order['delivery_address'] is Map?order['delivery_address'] as Map:<String,dynamic>{};
    final sellers=order['seller_order_fulfillments'] as List? ?? [];
    final shipments=order['shiprocket_shipments'] as List? ?? [];
    final assignments=order['delivery_assignments'] as List? ?? [];
    final returns=order['return_requests'] as List? ?? [];
    final cancellations=order['customer_order_cancellation_requests'] as List? ?? [];
    final refundRequests=order['order_refund_requests'] as List? ?? [];
    final shiprocketReturns=order['shiprocket_returns'] as List? ?? [];
    final returnSellers=<String, String>{};
    for(final raw in items) { if(raw is Map && raw['seller_id']!=null) { final seller=raw['seller_profiles'] is Map ? raw['seller_profiles'] as Map : <String,dynamic>{}; returnSellers[raw['seller_id'].toString()]=(seller['store_name']??'Seller').toString(); } }
    final deliveryTimes=shipments.map((s)=>s is Map?DateTime.tryParse(s['delivered_at']?.toString()??''):null).whereType<DateTime>().toList();
    final latestDelivery=deliveryTimes.isEmpty?null:deliveryTimes.reduce((a,b)=>a.isAfter(b)?a:b);
    final refundWindowOpen=latestDelivery!=null&&DateTime.now().isBefore(latestDelivery.add(const Duration(hours:24)));
    final total=(order['subtotal'] as num?)?.toDouble()??0;
    final addressLine=[address['address_line1'],address['address_line2'],address['landmark']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', ');
    final cityLine=[address['city'],address['district'],address['state'],address['pincode']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', ');
    return Scaffold(appBar:AppBar(title:const Text('Order Details')),body:ListView(padding:const EdgeInsets.fromLTRB(14,12,14,28),children:[
      _section(context,'Order Summary',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Order #${order['id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:18)),
        const SizedBox(height:8),
        _line(context,'Order Date',_date(order['created_at'])),
        _line(context,'Order Status',_title(order['status'])),
        _line(context,'Payment Method',_title(order['payment_method'])),
        _line(context,'Payment Status',_title(order['payment_status'])),
      ])),
      _section(context,'Products (${items.length})',Column(children:[
        for(final raw in items) if(raw is Map) Builder(builder:(context){
          final p=raw['products'] is Map?raw['products'] as Map:<String,dynamic>{};
          final paths=p['image_paths'];final image=paths is List&&paths.isNotEmpty?paths.first?.toString():null;
          final qty=(raw['quantity'] as num?)?.toDouble()??0;final price=(raw['unit_price'] as num?)?.toDouble()??0;
          return Padding(padding:const EdgeInsets.only(bottom:13),child:Row(children:[
            ClipRRect(borderRadius:BorderRadius.circular(10),child:SizedBox(width:76,height:76,child:image==null||image.isEmpty
              ?Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.agriculture_outlined))
              :Image.network(image,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.image_not_supported_outlined))))),
            const SizedBox(width:11),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(p['name']?.toString()??'Product',style:const TextStyle(fontWeight:FontWeight.w800)),
              Text('Qty: ${qty.toStringAsFixed(qty%1==0?0:2)} ${p['unit']??''}',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
              Text('₹${price.toStringAsFixed(2)} / Unit',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
            ])),Text('₹${(qty*price).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900)),
          ]));
        }),
      ])),
      if(order['status']=='delivered') _section(context,'Product Reviews',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        for(final raw in items) if(raw is Map) _OrderItemReview(orderItem:Map<String,dynamic>.from(raw),orderStatus:order['status']?.toString()??''),
      ])),
      _section(context,'Delivery Address',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _line(context,'Name',address['recipient_name']?.toString()??''),
        _line(context,'Phone',address['phone']?.toString()??''),
        _line(context,'Address',addressLine),_line(context,'City',cityLine),
        if(address['is_test_order']==true) const Text('TEST ORDER • DO NOT SHIP',style:TextStyle(color:Colors.orange,fontWeight:FontWeight.w900)),
      ])),
      _section(context,'Delivery Tracking',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _line(context,'Order Status',_title(order['status'])),
        if(shipments.isEmpty) const Text('Tracking Will Appear After The Seller Or Admin Creates A Delivery Shipment.'),
        for(final raw in shipments) if(raw is Map)...[
          _line(context,'Courier',raw['courier_name']?.toString()??'Courier Pending'),
          _line(context,'AWB Number',raw['awb_code']?.toString()??'Not Assigned'),
          _line(context,'Delivery Status',_title(raw['current_status'])),
          if(raw['etd']!=null)_line(context,'Expected Delivery',_date(raw['etd'])),
          if(raw['tracking_url']!=null&&raw['tracking_url'].toString().isNotEmpty)
            Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:()=>launchUrl(Uri.parse(raw['tracking_url'].toString()),mode:LaunchMode.externalApplication),icon:const Icon(Icons.open_in_new),label:const Text('Open Delivery Tracking'))),
        ],
        for(final raw in assignments) if(raw is Map)...[
          _line(context,'Delivery Partner',((raw['delivery_partner_profiles'] as Map?)?['full_name']??'Not Assigned').toString()),
          _line(context,'Partner Status',_title(raw['status'])),
          if(raw['proof_note']!=null)_line(context,'Delivery Note',raw['proof_note'].toString()),
        ],
      ])),
      _section(context,'Seller Updates',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(sellers.isEmpty)const Text('Seller Has Not Updated This Order Yet.'),
        for(final raw in sellers) if(raw is Map)_line(context,((raw['seller_profiles'] as Map?)?['store_name']??'Seller').toString(),_title(raw['status'])),
      ])),
      _section(context,'Price Details',Column(children:[
        _line(context,'Items Subtotal','₹${total.toStringAsFixed(2)}'),
        _line(context,'Delivery Charge',((order['delivery_fee'] as num?)??0)<=0?'FREE':'₹${((order['delivery_fee'] as num?)??0).toStringAsFixed(2)}'),const Divider(),
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Total Amount',style:TextStyle(fontWeight:FontWeight.w900,fontSize:15)),Text('₹${((order['total_amount'] as num?)??total).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17))]),
      ])),
      if(refundRequests.isNotEmpty)_section(context,'Refund Request',Column(children:[for(final raw in refundRequests)if(raw is Map)_line(context,'Refund Status',_title(raw['status']))])),
      if(order['status']=='delivered')_section(context,'Shiprocket Reverse Pickup',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Choose A Return Reason And Confirm The Live Courier Charge Before Booking Reverse Pickup.'),
        for(final entry in returnSellers.entries) ...[
          Builder(builder:(context){
            Map? existing;
            for(final raw in shiprocketReturns) { if(raw is Map && raw['seller_id']?.toString()==entry.key) { existing=raw; break; } }
            if(existing!=null) return ListTile(
              contentPadding:EdgeInsets.zero,
              title:Text(entry.value,style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text('Return: '+(existing['current_status']??existing['status']??'Processing').toString()+' • AWB: '+(existing['awb_code']??'Pending').toString()),
              trailing:existing['tracking_url']!=null?IconButton(onPressed:()=>launchUrl(Uri.parse(existing!['tracking_url'].toString()),mode:LaunchMode.externalApplication),icon:const Icon(Icons.open_in_new)):null,
            );
            return ShiprocketReversePickupButton(orderId:order['id'].toString(),sellerId:entry.key,sellerName:entry.value);
          }),
        ],
      ])),
      if(returns.isNotEmpty)_section(context,'Return / Refund',Column(children:[
        for(final raw in returns)if(raw is Map)_line(context,'Return Status',_title(raw['status'])),
      ])),
      if(order['status']=='delivered'&&refundWindowOpen&&refundRequests.isEmpty)FilledButton.icon(onPressed:()=>_createOrderRefundRequest(context,order['id'].toString()),icon:const Icon(Icons.currency_rupee),label:const Text('Request Refund (24 Hours)')),
      if(refundRequests.isNotEmpty)const Text('Refund Requests Can Be Submitted Within 24 Hours After Delivery. Approved Refunds Are Sent Back To Your Original Payment Method Through Razorpay.'),
      if(cancellations.isNotEmpty)_section(context,'Cancellation Request',Text('Status: ${(cancellations.first as Map)['status']}')),
      if((order['status']=='pending'||order['status']=='confirmed')&&cancellations.isEmpty)OutlinedButton.icon(onPressed:()=>_createCancellationRequest(context,order['id'].toString()),icon:const Icon(Icons.cancel_outlined),label:const Text('Request Order Cancellation')),
    ]));
  }
}

// Kept as a dedicated tracking screen for order-detail navigation.
// ignore: unused_element
class _ShiprocketTrackingPage extends StatelessWidget {
  const _ShiprocketTrackingPage({required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final db = Supabase.instance.client;
    return Scaffold(
      appBar: AppBar(title: const Text('Track Order')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: db.from('shiprocket_shipments').select().eq('order_id', orderId).order('created_at'),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Tracking details are not available yet.'));
          }
          final shipments = snapshot.data ?? [];
          if (shipments.isEmpty) {
            return const Center(child: Text('Delivery Shipment Has Not Been Created Yet.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                shipments.length > 1 ? 'Seller-wise parcel tracking' : 'Parcel tracking',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(shipments.length.toString() + ' parcel(s) in this order'),
              const SizedBox(height: 12),
              for (final shipment in shipments)
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shipment['courier_name']?.toString() ?? 'Delivery Partner',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 4),
                        Text('AWB: ' + (shipment['awb_code']?.toString() ?? 'Pending')),
                        Text('Current status: ' + (shipment['current_status']?.toString() ?? 'Order received')),
                        if (shipment['tracking_url'] != null)
                          TextButton.icon(
                            onPressed: () => launchUrl(
                              Uri.parse(shipment['tracking_url'].toString()),
                              mode: LaunchMode.externalApplication,
                            ),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Track Delivery'),
                          ),
                        const Divider(),
                        const Text('Courier updates', style: TextStyle(fontWeight: FontWeight.w800)),
                        FutureBuilder<List<Map<String, dynamic>>>(
                          future: db.from('shiprocket_tracking_events')
                              .select().eq('shipment_id', shipment['id']).order('event_time'),
                          builder: (context, eventsSnapshot) {
                            if (eventsSnapshot.connectionState == ConnectionState.waiting) {
                              return const Padding(
                                padding: EdgeInsets.all(12),
                                child: Center(child: CircularProgressIndicator()),
                              );
                            }
                            final events = eventsSnapshot.data ?? [];
                            if (events.isEmpty) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text('Delivery Updates Will Appear Here As The Parcel Moves.'),
                              );
                            }
                            return Column(
                              children: [
                                for (final event in events)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.radio_button_checked),
                                    title: Text(event['status']?.toString() ?? 'Update'),
                                    subtitle: Text(
                                      [
                                        event['location'],
                                        event['remarks'],
                                        event['event_time'],
                                      ].where((value) => value != null && value.toString().isNotEmpty).join(' • '),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.onSignIn,required this.onOrdersTap});
  final VoidCallback onSignIn;
  final VoidCallback onOrdersTap;
  @override Widget build(BuildContext context) {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null)return Scaffold(appBar:AppBar(title:const Text('More')),body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const CircleAvatar(radius:34,child:Icon(Icons.person_outline,size:36)),const SizedBox(height:12),
      const Text('Welcome to WORKLY FARM',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
      const SizedBox(height:8),const Text('Sign in to view your profile, orders and seller tools.',textAlign:TextAlign.center),
      const SizedBox(height:18),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:onSignIn,icon:const Icon(Icons.login),label:const Text('Sign in / Register'))),
    ]))));
    return _MoreAccountHub(user:user,onOrdersTap:onOrdersTap);
  }
}
class _MoreAccountHub extends StatefulWidget {
  const _MoreAccountHub({required this.user,required this.onOrdersTap});
  final User user;
  final VoidCallback onOrdersTap;
  @override State<_MoreAccountHub> createState()=>_MoreAccountHubState();
}
class _MoreAccountHubState extends State<_MoreAccountHub>{
  Map<String,dynamic>? profile;bool loading=true;
  @override void initState(){super.initState();_load();}
  Future<void> _load()async{try{profile=await Supabase.instance.client.from('profiles').select('full_name,phone,role,avatar_url').eq('id',widget.user.id).maybeSingle();}catch(_){}if(mounted)setState(()=>loading=false);}
  Future<void> _openProfile()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _ProfileDetailsPage()));await _load();}
  Widget _option(IconData icon,String label,VoidCallback tap)=>Card(margin:const EdgeInsets.only(bottom:9),clipBehavior:Clip.antiAlias,child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:4),leading:Icon(icon,color:Theme.of(context).colorScheme.primary),title:Text(label,style:const TextStyle(fontWeight:FontWeight.w700)),trailing:const Icon(Icons.chevron_right),onTap:tap));
  @override Widget build(BuildContext context){
    final name=(profile?['full_name']??widget.user.userMetadata?['full_name']??'').toString();
    final avatar=(profile?['avatar_url']??widget.user.userMetadata?['avatar_url']??widget.user.userMetadata?['picture'])?.toString();
    final isOwner=widget.user.email?.toLowerCase()=='gohilvishal7600@gmail.com'&&profile?['role']=='admin';
    return Scaffold(appBar:AppBar(title:const Text('More')),body:ListView(padding:const EdgeInsets.all(16),children:[
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
        CircleAvatar(radius:29,backgroundImage:avatar!=null&&avatar.isNotEmpty?NetworkImage(avatar):null,child:avatar==null||avatar.isEmpty?const Icon(Icons.person,size:30):null),
        const SizedBox(width:13),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(loading?'Loading profile…':(name.isEmpty?'Your profile':name),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:3),Text(widget.user.email??'',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
        ])),
      ]))),
      const SizedBox(height:12),
      _option(Icons.person_outline,'View / Edit profile',_openProfile),
      _option(Icons.location_on_outlined,'Manage Addresses',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CustomerAddressesPage()))),
      _option(Icons.insights_outlined,'Performance',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const CustomerTrustPage()))),
      _option(Icons.receipt_long_outlined,'My orders',widget.onOrdersTap),
      _option(Icons.storefront_outlined,'Sell on WORKLY FARM',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SellerPortalPage()))),
      if(isOwner)...[
        _option(Icons.admin_panel_settings_outlined,'Admin moderation',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const FarmAdminPage()))),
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
  final name=TextEditingController(),phone=TextEditingController();bool loading=true,saving=false,editing=false,uploadingAvatar=false;String? error,avatarUrl,customerCode;
  @override void initState(){super.initState();_load();}
  @override void dispose(){name.dispose();phone.dispose();super.dispose();}
  Future<void> _load()async{try{final user=Supabase.instance.client.auth.currentUser;if(user==null)throw Exception('Sign in required.');final row=await Supabase.instance.client.from('profiles').select('full_name,phone,avatar_url,customer_code').eq('id',user.id).maybeSingle();name.text=(row?['full_name']??user.userMetadata?['full_name']??'').toString();phone.text=(row?['phone']??'').toString();avatarUrl=row?['avatar_url']?.toString();customerCode=row?['customer_code']?.toString();}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
  Future<void> _pickAvatar()async{
    final user=Supabase.instance.client.auth.currentUser;if(user==null)return;
    try{
      final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85,maxWidth:1200,maxHeight:1200);
      if(picked==null)return;
      setState(()=>uploadingAvatar=true);
      final bytes=await picked.readAsBytes();
      final ext=picked.name.toLowerCase().endsWith('.png')?'png':picked.name.toLowerCase().endsWith('.webp')?'webp':'jpg';
      final path='${user.id}/avatar.$ext';
      final contentType=ext=='png'?'image/png':ext=='webp'?'image/webp':'image/jpeg';
      await Supabase.instance.client.storage.from('profile-avatars').uploadBinary(path,bytes,fileOptions:FileOptions(contentType:contentType,upsert:true));
      final url=Supabase.instance.client.storage.from('profile-avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'avatar_url':'$url?v=${DateTime.now().millisecondsSinceEpoch}','updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',user.id);
      if(mounted)setState(()=>avatarUrl='$url?v=${DateTime.now().millisecondsSinceEpoch}');
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Profile photo upload failed: $e')));}
    finally{if(mounted)setState(()=>uploadingAvatar=false);}
  }
  Widget _profileValue(String label,String value)=>Padding(padding:const EdgeInsets.only(bottom:14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
    const SizedBox(height:4),Text(value.isEmpty?'Not added':value,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w600)),
  ]));
  Future<void> _save()async{final user=Supabase.instance.client.auth.currentUser;if(user==null)return;setState(()=>saving=true);try{await Supabase.instance.client.from('profiles').update({'full_name':name.text.trim(),'phone':phone.text.trim(),'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',user.id);if(!mounted)return;ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Profile updated successfully.')));Navigator.pop(context);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Profile update failed: $e')));}finally{if(mounted)setState(()=>saving=false);}}
  @override Widget build(BuildContext context){final user=Supabase.instance.client.auth.currentUser;return Scaffold(appBar:AppBar(title:const Text('Profile details')),body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(18),children:[
    Center(child:Column(children:[
      CircleAvatar(radius:48,backgroundImage:avatarUrl!=null&&avatarUrl!.isNotEmpty?NetworkImage(avatarUrl!):null,child:avatarUrl==null||avatarUrl!.isEmpty?Text((name.text.isEmpty?(user?.email??'U').substring(0,1):name.text.substring(0,1)).toUpperCase(),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w800)):null),
    ])),
    const SizedBox(height:18),Text('Email',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),const SizedBox(height:5),Text(user?.email??'—',style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700)),
    const SizedBox(height:18),
    if(!editing)...[
      _profileValue('Customer ID',customerCode??'Not Assigned'),
      _profileValue('Full name',name.text),
      _profileValue('Phone number',phone.text.isEmpty?'Not added':phone.text),
      const SizedBox(height:20),
      SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()=>setState(()=>editing=true),icon:const Icon(Icons.edit_outlined),label:const Text('Edit profile'))),
      const SizedBox(height:8),
      TextButton.icon(onPressed:uploadingAvatar?null:_pickAvatar,icon:uploadingAvatar?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.add_a_photo_outlined),label:Text(uploadingAvatar?'Uploading photo…':(avatarUrl==null||avatarUrl!.isEmpty?'Add profile photo':'Change profile photo'))),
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
    padding:const EdgeInsets.all(16),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:.62),itemCount:products.length,
    itemBuilder:(context,index){final p=products[index];return Card(clipBehavior:Clip.antiAlias,child:InkWell(
      onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>onAdd(p)))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:Stack(children:[
          Positioned.fill(child:Container(width:double.infinity,color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,child:p.imageUrl==null?Text(p.emoji,style:const TextStyle(fontSize:48)):Image.network(p.imageUrl!,fit:BoxFit.cover,width:double.infinity,errorBuilder:(_,__,___)=>Text(p.emoji,style:const TextStyle(fontSize:48))))),
          Positioned(top:3,right:3,child:_ProductFavoriteButton(product:p)),
        ])),
        Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(p.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
          if(p.sellerName!=null||p.sellerLogoUrl!=null)Padding(padding:const EdgeInsets.only(top:4,bottom:3),child:Row(children:[
            CircleAvatar(radius:9,backgroundImage:(p.sellerLogoUrl?.isNotEmpty??false)?NetworkImage(p.sellerLogoUrl!):null,child:(p.sellerLogoUrl?.isNotEmpty??false)?null:const Icon(Icons.storefront,size:11)),
            const SizedBox(width:5),Expanded(child:Text(p.sellerName??'Seller',maxLines:1,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.bodySmall)),
          ])),
          const SizedBox(height:4),
          _ProductPriceBlock(product:p,compact:true),
          const SizedBox(height:6),
          _ProductRatingInline(product:p),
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
class _CustomerAddressesPageState extends State<_CustomerAddressesPage> {
  final db = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> rows = [];

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    try {
      final user = db.auth.currentUser!;
      final result = await db.from('customer_addresses').select('*')
          .eq('user_id', user.id).order('is_default', ascending: false).order('created_at', ascending: false);
      if (mounted) setState(() => rows = List<Map<String, dynamic>>.from(result));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address load failed: $error')));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    final label = TextEditingController(text: row?['label']?.toString() ?? 'Home');
    final name = TextEditingController(text: row?['recipient_name']?.toString() ?? '');
    final phone = TextEditingController(text: row?['phone']?.toString() ?? '');
    final line1 = TextEditingController(text: row?['address_line1']?.toString() ?? '');
    final line2 = TextEditingController(text: row?['address_line2']?.toString() ?? '');
    final landmark = TextEditingController(text: row?['landmark']?.toString() ?? '');
    final city = TextEditingController(text: row?['city']?.toString() ?? '');
    final district = TextEditingController(text: row?['district']?.toString() ?? '');
    final state = TextEditingController(text: row?['state']?.toString() ?? '');
    final pincode = TextEditingController(text: row?['pincode']?.toString() ?? '');
    String countryName = (row?['country_name'] ?? 'India').toString();
    String countryCode = (row?['country_code'] ?? 'IN').toString();
    String phoneCountryCode = (row?['phone_country_code'] ?? '91').toString();
    bool isDefault = row?['is_default'] == true || rows.isEmpty;

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final fields = <(String, TextEditingController)>[
              ('Label (Home / Work)', label), ('Full name', name),
              ('Mobile Number (Without Country Code)', phone),
              ('House / Street / Village', line1), ('Area / Address Line 2', line2),
              ('Landmark', landmark), ('City', city), ('District / Region', district),
              ('State / Province', state), ('Postal / ZIP Code', pincode),
            ];
            return AlertDialog(
              title: Text(row == null ? 'Add address' : 'Edit address'),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => showCountryPicker(
                          context: dialogContext,
                          showPhoneCode: true,
                          onSelect: (country) => setDialogState(() {
                            countryName = country.name;
                            countryCode = country.countryCode;
                            phoneCountryCode = country.phoneCode;
                          }),
                        ),
                        child: InputDecorator(
                          decoration: const InputDecoration(labelText: 'Country', border: OutlineInputBorder()),
                          child: Row(children: [
                            Expanded(child: Text(countryName)),
                            Text('+ $phoneCountryCode', style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(width: 6), const Icon(Icons.arrow_drop_down),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final field in fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: TextField(
                            controller: field.$2,
                            keyboardType: field.$1.contains('Mobile') || field.$1.contains('PIN')
                                ? TextInputType.phone : TextInputType.text,
                            decoration: InputDecoration(labelText: field.$1, border: const OutlineInputBorder()),
                          ),
                        ),
                      CheckboxListTile(
                        value: isDefault,
                        onChanged: (value) => setDialogState(() => isDefault = value ?? false),
                        title: const Text('Make default address'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                FilledButton(
                  onPressed: () {
                    final validPhone = RegExp(r'^[0-9]{6,15}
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(),
        'country_name': countryName, 'country_code': countryCode,
        'phone_country_code': phoneCountryCode, 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString() + ', ' +
                  (address['country_name'] ?? 'India').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(phone.text.trim());
                    final validPin = pincode.text.trim().isNotEmpty &&
                      (countryCode != 'IN' || RegExp(r'^[0-9]{6}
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(), 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(pincode.text.trim()));
                    if (name.text.trim().isEmpty || !validPhone || line1.text.trim().isEmpty ||
                        city.text.trim().isEmpty || state.text.trim().isEmpty || !validPin || countryCode.isEmpty) {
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(), 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(phone.text.trim())&&line1.text.trim().isNotEmpty&&city.text.trim().isNotEmpty&&state.text.trim().isNotEmpty&&pin.text.trim().isNotEmpty&&(checkoutCountryCode!='IN'||RegExp(r'^[0-9]{6}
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
      final session=db.auth.currentSession;if(session==null)throw Exception('Sign in again before checking delivery rates.');
      final rateResponse=await http.post(Uri.parse('$supabaseUrl/functions/v1/shiprocket-rate-quote'),headers:{'Authorization':'Bearer ${session.accessToken}','apikey':supabasePublishableKey,'Content-Type':'application/json'},body:jsonEncode({'delivery_pincode':snapshot['pincode'],'payment_method':result['payment']}));
      final rateBody=jsonDecode(rateResponse.body) as Map<String,dynamic>;
      if(rateResponse.statusCode<200||rateResponse.statusCode>=300)throw Exception(rateBody['error']?.toString()??'Could not calculate delivery charge.');
      final rates=rateBody['rates'] is List?rateBody['rates'] as List:[];
      final subtotal=rows.fold<double>(0,(sum,row){final p=row['products'] is Map?row['products'] as Map:{};return sum+(((p['price'] as num? ?? 0)*(row['quantity'] as num? ?? 0)).toDouble());});
      final accepted=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Free Delivery'),content:SizedBox(width:420,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        for(final item in rates)if(item is Map)Padding(padding:const EdgeInsets.only(bottom:9),child:Text('${item['store_name']??'Seller'} • Free Delivery',style:const TextStyle(fontSize:13))),
        const Divider(),Text('Items Subtotal: ₹${subtotal.toStringAsFixed(2)}'),
        const Text('Delivery Charge: FREE',style:TextStyle(fontWeight:FontWeight.w700)),
        const SizedBox(height:8),Text('You Pay: ₹${subtotal.toStringAsFixed(2)}',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),const Text('Delivery Charges Are Paid By The Seller.',style:TextStyle(fontSize:11)),
      ]))),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Confirm Order'))]));
      if(accepted!=true)return;
      final orderId=await db.rpc('place_order_from_cart_with_delivery',params:{'p_delivery_address':snapshot,'p_payment_method':result['payment'],'p_delivery_quote':rateBody});
      _refresh();
      if(result['payment']=='cod'){
        await _autoBookDelivery(orderId.toString());
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('COD Order Placed: $orderId')));
      }else{await _startRazorpayPayment(orderId.toString(),addressData['phone'].toString());}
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
      'name': 'Workly Mart',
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
        if (snap.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Cart unavailable', subtitle: 'Please Try Again Later.');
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
              return Card(elevation:0,clipBehavior:Clip.antiAlias,
                shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),
                  side:BorderSide(color:Theme.of(context).colorScheme.outlineVariant)),
                child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[
                  ClipRRect(borderRadius:BorderRadius.circular(12),child:SizedBox(width:88,height:92,
                    child:(p['image_paths'] is List&&(p['image_paths'] as List).isNotEmpty)
                      ?Image.network((p['image_paths'] as List).first.toString(),fit:BoxFit.cover,
                        errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,
                          child:const Icon(Icons.image_not_supported_outlined,size:30)))
                      :Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,
                        child:const Icon(Icons.shopping_bag_outlined,size:30)))),
                  const SizedBox(width:12),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text(p['name']?.toString()??'Product',maxLines:2,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(fontWeight:FontWeight.w800,fontSize:14)),
                    const SizedBox(height:5),
                    Text('₹${p['price']??0} / ${p['unit']??'unit'}',
                      style:const TextStyle(fontWeight:FontWeight.w900,color:Color(0xFF176B3A))),
                    const SizedBox(height:8),
                    Row(children:[
                      IconButton(visualDensity:VisualDensity.compact,onPressed:()=>_changeQuantity(row['id'].toString(),q-1),
                        icon:const Icon(Icons.remove_circle_outline)),
                      Text(q.toString(),style:const TextStyle(fontWeight:FontWeight.w800)),
                      IconButton(visualDensity:VisualDensity.compact,onPressed:()=>_changeQuantity(row['id'].toString(),q+1),
                        icon:const Icon(Icons.add_circle_outline)),
                    ]),
                  ])),
                ])));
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
        Text(registering ? 'Create your account' : 'Welcome to Workly Mart',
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
          child: Text(registering ? 'Already have an account? Sign in' : 'New to Workly Mart? Create account'),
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

Future<void> _createOrderRefundRequest(BuildContext context,String orderId) async {
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Request Refund'),content:TextField(controller:reason,maxLines:3,decoration:const InputDecoration(labelText:'Refund Reason',hintText:'Describe the issue')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;
  if(reason.text.trim().length<5)throw Exception('Enter a refund reason with at least 5 characters.');
  await Supabase.instance.client.rpc('request_order_refund',params:{'p_order_id':orderId,'p_reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Refund Request Submitted. Admin Review Is Pending.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Request Failed: $e')));}
 finally{reason.dispose();}
}

class _OrdersPage extends StatelessWidget {
  const _OrdersPage();

  String _title(dynamic value) => (value ?? 'Pending').toString().replaceAll('_', ' ')
      .split(' ').map((v) => v.isEmpty ? v : '${v[0].toUpperCase()}${v.substring(1)}').join(' ');

  String _date(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (d == null) return 'Date Not Available';
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${m[d.month-1]} ${d.year} • ${h}:${d.minute.toString().padLeft(2,'0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'Your Orders', subtitle: 'Sign In To View Your Purchases.');
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Supabase.instance.client.from('orders').select(
        'id,status,subtotal,delivery_fee,total_amount,created_at,payment_status,payment_method,delivery_address,'
        'order_items(id,product_id,seller_id,quantity,unit_price,products(id,name,unit,image_paths),seller_profiles(store_name)),'
        'seller_order_fulfillments(status,seller_profiles(store_name)),'
        'delivery_assignments(id,status,proof_note,delivery_partner_profiles(full_name,phone)),'
        'return_requests(id,status),order_refund_requests(id,status,requested_amount,created_at),customer_order_cancellation_requests(id,status),shiprocket_shipments(id,awb_code,courier_name,tracking_url,current_status,etd,delivered_at),shiprocket_returns(id,seller_id,awb_code,courier_name,status,current_status,tracking_url,return_reason)'
      ).order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Orders Unavailable', subtitle: 'Please Try Again Later.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'No Orders Yet', subtitle: 'Your Purchases Will Appear Here.');
        return ListView.separated(
          padding: const EdgeInsets.all(14), itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final row = rows[index];
            final items = row['order_items'] is List ? row['order_items'] as List : <dynamic>[];
            final first = items.isNotEmpty && items.first is Map ? items.first as Map : <String,dynamic>{};
            final product = first['products'] is Map ? first['products'] as Map : <String,dynamic>{};
            final paths = product['image_paths'];
            final image = paths is List && paths.isNotEmpty ? paths.first?.toString() : null;
            final shipments = row['shiprocket_shipments'] as List? ?? [];
            final delivery = row['delivery_assignments'] as List? ?? [];
            final tracking = shipments.isNotEmpty
              ? _title((shipments.first as Map)['current_status'] ?? 'Shipment Created')
              : delivery.isNotEmpty ? 'Delivery ${_title((delivery.first as Map)['status'])}' : 'Delivery Tracking Not Available Yet';
            return Card(clipBehavior: Clip.antiAlias, child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _OrderDetailsPage(order: row))),
              child: Padding(padding: const EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('Order #${row['id'].toString().substring(0,8)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Chip(label: Text(_title(row['status']), style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  ClipRRect(borderRadius: BorderRadius.circular(11), child: SizedBox(width: 88,height: 88, child: image == null || image.isEmpty
                    ? Container(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.agriculture_outlined,size:34))
                    : Image.network(image,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.image_not_supported_outlined))))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(product['name']?.toString() ?? (items.length > 1 ? '${items.length} Products' : 'Product'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800,fontSize:15)),
                    if (first.isNotEmpty) Text('Qty: ${first['quantity']} ${product['unit'] ?? ''}',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                    if (items.length > 1) Text('+ ${items.length-1} More Item(s)',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                    const SizedBox(height:5),
                    Text(_date(row['created_at']),style:TextStyle(fontSize:11,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                  ])),
                  Text('₹${((row['total_amount'] as num?)??(row['subtotal'] as num?)??0).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900)),
                ]),
                const SizedBox(height: 11), const Divider(height: 1), const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.local_shipping_outlined,size:18,color:Theme.of(context).colorScheme.primary),
                  const SizedBox(width:7), Expanded(child:Text(tracking,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant))),
                  Text('View Details',style:TextStyle(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w800,fontSize:12)),
                  Icon(Icons.chevron_right,color:Theme.of(context).colorScheme.primary,size:18),
                ]),
              ])),
            ));
          },
        );
      },
    );
  }
}

class _OrderItemReview extends StatefulWidget{
 const _OrderItemReview({required this.orderItem,required this.orderStatus});final Map<String,dynamic> orderItem;final String orderStatus;
 @override State<_OrderItemReview> createState()=>_OrderItemReviewState();
}
class _OrderItemReviewState extends State<_OrderItemReview>{
 final controller=TextEditingController();int rating=5;bool loading=true,saving=false,editing=false;Map<String,dynamic>? existing;
 @override void initState(){super.initState();_load();}@override void dispose(){controller.dispose();super.dispose();}
 Future<void> _load()async{final user=Supabase.instance.client.auth.currentUser;final id=widget.orderItem['id']?.toString();if(user==null||id==null||widget.orderStatus!='delivered'){if(mounted)setState(()=>loading=false);return;}
  try{final row=await Supabase.instance.client.from('product_reviews').select('id,rating,review_text').eq('order_item_id',id).eq('customer_id',user.id).maybeSingle();if(mounted)setState((){existing=row;if(row!=null){rating=(row['rating'] as num).toInt();controller.text=row['review_text']?.toString()??'';}loading=false;});}catch(_){if(mounted)setState(()=>loading=false);}}
 Future<void> _save()async{final user=Supabase.instance.client.auth.currentUser;final product=widget.orderItem['product_id']?.toString(),item=widget.orderItem['id']?.toString();if(user==null||product==null||item==null)return;if(controller.text.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Write A Short Review First.')));return;}setState(()=>saving=true);
  try{await Supabase.instance.client.from('product_reviews').upsert({'order_item_id':item,'product_id':product,'customer_id':user.id,'rating':rating,'review_text':controller.text.trim()},onConflict:'order_item_id');await _load();if(mounted){setState(()=>editing=false);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Review Saved.')));}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Review Could Not Be Saved: $e')));}finally{if(mounted)setState(()=>saving=false);}}
 @override Widget build(BuildContext context){final p=widget.orderItem['products'] is Map?widget.orderItem['products'] as Map:<String,dynamic>{};return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text(p['name']?.toString()??'Product',style:const TextStyle(fontWeight:FontWeight.w800)),
  if(loading)const LinearProgressIndicator() else if(existing!=null&&!editing)...[
   Row(children:[...List.generate(5,(i)=>Icon(i<rating?Icons.star:Icons.star_border,color:const Color(0xFFFFB300),size:19)),const SizedBox(width:8),const Text('Your Review')]),Text(controller.text),
   Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:()=>setState(()=>editing=true),icon:const Icon(Icons.edit_outlined,size:17),label:const Text('Edit Review'))),
  ]else...[
   const Text('Rate This Delivered Product'),Row(children:List.generate(5,(i)=>IconButton(onPressed:()=>setState(()=>rating=i+1),visualDensity:VisualDensity.compact,icon:Icon(i<rating?Icons.star:Icons.star_border,color:const Color(0xFFFFB300))))),
   TextField(controller:controller,maxLines:3,decoration:const InputDecoration(hintText:'Share Your Experience',border:OutlineInputBorder())),
   const SizedBox(height:8),SizedBox(width:double.infinity,child:FilledButton(onPressed:saving?null:_save,child:Text(saving?'Saving...':existing==null?'Submit Review':'Save Changes'))),
  ],
 ])));}
}
class _OrderDetailsPage extends StatelessWidget {
  const _OrderDetailsPage({required this.order});
  final Map<String,dynamic> order;

  String _title(dynamic v) => (v ?? 'Pending').toString().replaceAll('_',' ').split(' ')
      .map((x)=>x.isEmpty?x:'${x[0].toUpperCase()}${x.substring(1)}').join(' ');
  String _date(dynamic v) {
    final d=DateTime.tryParse(v?.toString()??'')?.toLocal();
    if(d==null)return 'Not Available';
    const m=['January','February','March','April','May','June','July','August','September','October','November','December'];
    final h=d.hour%12==0?12:d.hour%12;
    return '${d.day} ${m[d.month-1]} ${d.year} • ${h}:${d.minute.toString().padLeft(2,'0')} ${d.hour>=12?'PM':'AM'}';
  }
  Widget _section(BuildContext c,String title,Widget child)=>Card(child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(title,style:TextStyle(fontSize:16,fontWeight:FontWeight.w900,color:Theme.of(c).colorScheme.primary)),
    const SizedBox(height:12),child,
  ])));
  Widget _line(BuildContext c,String label,String value)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
    SizedBox(width:112,child:Text(label,style:TextStyle(fontSize:12,color:Theme.of(c).colorScheme.onSurfaceVariant))),
    Expanded(child:Text(value.isEmpty?'Not Available':value,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600))),
  ]));

  @override Widget build(BuildContext context) {
    final items=order['order_items'] is List?order['order_items'] as List:<dynamic>[];
    final address=order['delivery_address'] is Map?order['delivery_address'] as Map:<String,dynamic>{};
    final sellers=order['seller_order_fulfillments'] as List? ?? [];
    final shipments=order['shiprocket_shipments'] as List? ?? [];
    final assignments=order['delivery_assignments'] as List? ?? [];
    final returns=order['return_requests'] as List? ?? [];
    final cancellations=order['customer_order_cancellation_requests'] as List? ?? [];
    final refundRequests=order['order_refund_requests'] as List? ?? [];
    final shiprocketReturns=order['shiprocket_returns'] as List? ?? [];
    final returnSellers=<String, String>{};
    for(final raw in items) { if(raw is Map && raw['seller_id']!=null) { final seller=raw['seller_profiles'] is Map ? raw['seller_profiles'] as Map : <String,dynamic>{}; returnSellers[raw['seller_id'].toString()]=(seller['store_name']??'Seller').toString(); } }
    final deliveryTimes=shipments.map((s)=>s is Map?DateTime.tryParse(s['delivered_at']?.toString()??''):null).whereType<DateTime>().toList();
    final latestDelivery=deliveryTimes.isEmpty?null:deliveryTimes.reduce((a,b)=>a.isAfter(b)?a:b);
    final refundWindowOpen=latestDelivery!=null&&DateTime.now().isBefore(latestDelivery.add(const Duration(hours:24)));
    final total=(order['subtotal'] as num?)?.toDouble()??0;
    final addressLine=[address['address_line1'],address['address_line2'],address['landmark']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', ');
    final cityLine=[address['city'],address['district'],address['state'],address['pincode']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', ');
    return Scaffold(appBar:AppBar(title:const Text('Order Details')),body:ListView(padding:const EdgeInsets.fromLTRB(14,12,14,28),children:[
      _section(context,'Order Summary',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Order #${order['id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:18)),
        const SizedBox(height:8),
        _line(context,'Order Date',_date(order['created_at'])),
        _line(context,'Order Status',_title(order['status'])),
        _line(context,'Payment Method',_title(order['payment_method'])),
        _line(context,'Payment Status',_title(order['payment_status'])),
      ])),
      _section(context,'Products (${items.length})',Column(children:[
        for(final raw in items) if(raw is Map) Builder(builder:(context){
          final p=raw['products'] is Map?raw['products'] as Map:<String,dynamic>{};
          final paths=p['image_paths'];final image=paths is List&&paths.isNotEmpty?paths.first?.toString():null;
          final qty=(raw['quantity'] as num?)?.toDouble()??0;final price=(raw['unit_price'] as num?)?.toDouble()??0;
          return Padding(padding:const EdgeInsets.only(bottom:13),child:Row(children:[
            ClipRRect(borderRadius:BorderRadius.circular(10),child:SizedBox(width:76,height:76,child:image==null||image.isEmpty
              ?Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.agriculture_outlined))
              :Image.network(image,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.image_not_supported_outlined))))),
            const SizedBox(width:11),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(p['name']?.toString()??'Product',style:const TextStyle(fontWeight:FontWeight.w800)),
              Text('Qty: ${qty.toStringAsFixed(qty%1==0?0:2)} ${p['unit']??''}',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
              Text('₹${price.toStringAsFixed(2)} / Unit',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
            ])),Text('₹${(qty*price).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900)),
          ]));
        }),
      ])),
      if(order['status']=='delivered') _section(context,'Product Reviews',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        for(final raw in items) if(raw is Map) _OrderItemReview(orderItem:Map<String,dynamic>.from(raw),orderStatus:order['status']?.toString()??''),
      ])),
      _section(context,'Delivery Address',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _line(context,'Name',address['recipient_name']?.toString()??''),
        _line(context,'Phone',address['phone']?.toString()??''),
        _line(context,'Address',addressLine),_line(context,'City',cityLine),
        if(address['is_test_order']==true) const Text('TEST ORDER • DO NOT SHIP',style:TextStyle(color:Colors.orange,fontWeight:FontWeight.w900)),
      ])),
      _section(context,'Delivery Tracking',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _line(context,'Order Status',_title(order['status'])),
        if(shipments.isEmpty) const Text('Tracking Will Appear After The Seller Or Admin Creates A Delivery Shipment.'),
        for(final raw in shipments) if(raw is Map)...[
          _line(context,'Courier',raw['courier_name']?.toString()??'Courier Pending'),
          _line(context,'AWB Number',raw['awb_code']?.toString()??'Not Assigned'),
          _line(context,'Delivery Status',_title(raw['current_status'])),
          if(raw['etd']!=null)_line(context,'Expected Delivery',_date(raw['etd'])),
          if(raw['tracking_url']!=null&&raw['tracking_url'].toString().isNotEmpty)
            Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:()=>launchUrl(Uri.parse(raw['tracking_url'].toString()),mode:LaunchMode.externalApplication),icon:const Icon(Icons.open_in_new),label:const Text('Open Delivery Tracking'))),
        ],
        for(final raw in assignments) if(raw is Map)...[
          _line(context,'Delivery Partner',((raw['delivery_partner_profiles'] as Map?)?['full_name']??'Not Assigned').toString()),
          _line(context,'Partner Status',_title(raw['status'])),
          if(raw['proof_note']!=null)_line(context,'Delivery Note',raw['proof_note'].toString()),
        ],
      ])),
      _section(context,'Seller Updates',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(sellers.isEmpty)const Text('Seller Has Not Updated This Order Yet.'),
        for(final raw in sellers) if(raw is Map)_line(context,((raw['seller_profiles'] as Map?)?['store_name']??'Seller').toString(),_title(raw['status'])),
      ])),
      _section(context,'Price Details',Column(children:[
        _line(context,'Items Subtotal','₹${total.toStringAsFixed(2)}'),
        _line(context,'Delivery Charge',((order['delivery_fee'] as num?)??0)<=0?'FREE':'₹${((order['delivery_fee'] as num?)??0).toStringAsFixed(2)}'),const Divider(),
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Total Amount',style:TextStyle(fontWeight:FontWeight.w900,fontSize:15)),Text('₹${((order['total_amount'] as num?)??total).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17))]),
      ])),
      if(refundRequests.isNotEmpty)_section(context,'Refund Request',Column(children:[for(final raw in refundRequests)if(raw is Map)_line(context,'Refund Status',_title(raw['status']))])),
      if(order['status']=='delivered')_section(context,'Shiprocket Reverse Pickup',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Choose A Return Reason And Confirm The Live Courier Charge Before Booking Reverse Pickup.'),
        for(final entry in returnSellers.entries) ...[
          Builder(builder:(context){
            Map? existing;
            for(final raw in shiprocketReturns) { if(raw is Map && raw['seller_id']?.toString()==entry.key) { existing=raw; break; } }
            if(existing!=null) return ListTile(
              contentPadding:EdgeInsets.zero,
              title:Text(entry.value,style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text('Return: '+(existing['current_status']??existing['status']??'Processing').toString()+' • AWB: '+(existing['awb_code']??'Pending').toString()),
              trailing:existing['tracking_url']!=null?IconButton(onPressed:()=>launchUrl(Uri.parse(existing!['tracking_url'].toString()),mode:LaunchMode.externalApplication),icon:const Icon(Icons.open_in_new)):null,
            );
            return ShiprocketReversePickupButton(orderId:order['id'].toString(),sellerId:entry.key,sellerName:entry.value);
          }),
        ],
      ])),
      if(returns.isNotEmpty)_section(context,'Return / Refund',Column(children:[
        for(final raw in returns)if(raw is Map)_line(context,'Return Status',_title(raw['status'])),
      ])),
      if(order['status']=='delivered'&&refundWindowOpen&&refundRequests.isEmpty)FilledButton.icon(onPressed:()=>_createOrderRefundRequest(context,order['id'].toString()),icon:const Icon(Icons.currency_rupee),label:const Text('Request Refund (24 Hours)')),
      if(refundRequests.isNotEmpty)const Text('Refund Requests Can Be Submitted Within 24 Hours After Delivery. Approved Refunds Are Sent Back To Your Original Payment Method Through Razorpay.'),
      if(cancellations.isNotEmpty)_section(context,'Cancellation Request',Text('Status: ${(cancellations.first as Map)['status']}')),
      if((order['status']=='pending'||order['status']=='confirmed')&&cancellations.isEmpty)OutlinedButton.icon(onPressed:()=>_createCancellationRequest(context,order['id'].toString()),icon:const Icon(Icons.cancel_outlined),label:const Text('Request Order Cancellation')),
    ]));
  }
}

// Kept as a dedicated tracking screen for order-detail navigation.
// ignore: unused_element
class _ShiprocketTrackingPage extends StatelessWidget {
  const _ShiprocketTrackingPage({required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final db = Supabase.instance.client;
    return Scaffold(
      appBar: AppBar(title: const Text('Track Order')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: db.from('shiprocket_shipments').select().eq('order_id', orderId).order('created_at'),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Tracking details are not available yet.'));
          }
          final shipments = snapshot.data ?? [];
          if (shipments.isEmpty) {
            return const Center(child: Text('Delivery Shipment Has Not Been Created Yet.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                shipments.length > 1 ? 'Seller-wise parcel tracking' : 'Parcel tracking',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(shipments.length.toString() + ' parcel(s) in this order'),
              const SizedBox(height: 12),
              for (final shipment in shipments)
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shipment['courier_name']?.toString() ?? 'Delivery Partner',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 4),
                        Text('AWB: ' + (shipment['awb_code']?.toString() ?? 'Pending')),
                        Text('Current status: ' + (shipment['current_status']?.toString() ?? 'Order received')),
                        if (shipment['tracking_url'] != null)
                          TextButton.icon(
                            onPressed: () => launchUrl(
                              Uri.parse(shipment['tracking_url'].toString()),
                              mode: LaunchMode.externalApplication,
                            ),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Track Delivery'),
                          ),
                        const Divider(),
                        const Text('Courier updates', style: TextStyle(fontWeight: FontWeight.w800)),
                        FutureBuilder<List<Map<String, dynamic>>>(
                          future: db.from('shiprocket_tracking_events')
                              .select().eq('shipment_id', shipment['id']).order('event_time'),
                          builder: (context, eventsSnapshot) {
                            if (eventsSnapshot.connectionState == ConnectionState.waiting) {
                              return const Padding(
                                padding: EdgeInsets.all(12),
                                child: Center(child: CircularProgressIndicator()),
                              );
                            }
                            final events = eventsSnapshot.data ?? [];
                            if (events.isEmpty) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text('Delivery Updates Will Appear Here As The Parcel Moves.'),
                              );
                            }
                            return Column(
                              children: [
                                for (final event in events)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.radio_button_checked),
                                    title: Text(event['status']?.toString() ?? 'Update'),
                                    subtitle: Text(
                                      [
                                        event['location'],
                                        event['remarks'],
                                        event['event_time'],
                                      ].where((value) => value != null && value.toString().isNotEmpty).join(' • '),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.onSignIn,required this.onOrdersTap});
  final VoidCallback onSignIn;
  final VoidCallback onOrdersTap;
  @override Widget build(BuildContext context) {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null)return Scaffold(appBar:AppBar(title:const Text('More')),body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const CircleAvatar(radius:34,child:Icon(Icons.person_outline,size:36)),const SizedBox(height:12),
      const Text('Welcome to WORKLY FARM',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
      const SizedBox(height:8),const Text('Sign in to view your profile, orders and seller tools.',textAlign:TextAlign.center),
      const SizedBox(height:18),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:onSignIn,icon:const Icon(Icons.login),label:const Text('Sign in / Register'))),
    ]))));
    return _MoreAccountHub(user:user,onOrdersTap:onOrdersTap);
  }
}
class _MoreAccountHub extends StatefulWidget {
  const _MoreAccountHub({required this.user,required this.onOrdersTap});
  final User user;
  final VoidCallback onOrdersTap;
  @override State<_MoreAccountHub> createState()=>_MoreAccountHubState();
}
class _MoreAccountHubState extends State<_MoreAccountHub>{
  Map<String,dynamic>? profile;bool loading=true;
  @override void initState(){super.initState();_load();}
  Future<void> _load()async{try{profile=await Supabase.instance.client.from('profiles').select('full_name,phone,role,avatar_url').eq('id',widget.user.id).maybeSingle();}catch(_){}if(mounted)setState(()=>loading=false);}
  Future<void> _openProfile()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _ProfileDetailsPage()));await _load();}
  Widget _option(IconData icon,String label,VoidCallback tap)=>Card(margin:const EdgeInsets.only(bottom:9),clipBehavior:Clip.antiAlias,child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:4),leading:Icon(icon,color:Theme.of(context).colorScheme.primary),title:Text(label,style:const TextStyle(fontWeight:FontWeight.w700)),trailing:const Icon(Icons.chevron_right),onTap:tap));
  @override Widget build(BuildContext context){
    final name=(profile?['full_name']??widget.user.userMetadata?['full_name']??'').toString();
    final avatar=(profile?['avatar_url']??widget.user.userMetadata?['avatar_url']??widget.user.userMetadata?['picture'])?.toString();
    final isOwner=widget.user.email?.toLowerCase()=='gohilvishal7600@gmail.com'&&profile?['role']=='admin';
    return Scaffold(appBar:AppBar(title:const Text('More')),body:ListView(padding:const EdgeInsets.all(16),children:[
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
        CircleAvatar(radius:29,backgroundImage:avatar!=null&&avatar.isNotEmpty?NetworkImage(avatar):null,child:avatar==null||avatar.isEmpty?const Icon(Icons.person,size:30):null),
        const SizedBox(width:13),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(loading?'Loading profile…':(name.isEmpty?'Your profile':name),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:3),Text(widget.user.email??'',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
        ])),
      ]))),
      const SizedBox(height:12),
      _option(Icons.person_outline,'View / Edit profile',_openProfile),
      _option(Icons.location_on_outlined,'Manage Addresses',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CustomerAddressesPage()))),
      _option(Icons.insights_outlined,'Performance',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const CustomerTrustPage()))),
      _option(Icons.receipt_long_outlined,'My orders',widget.onOrdersTap),
      _option(Icons.storefront_outlined,'Sell on WORKLY FARM',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SellerPortalPage()))),
      if(isOwner)...[
        _option(Icons.admin_panel_settings_outlined,'Admin moderation',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const FarmAdminPage()))),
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
  final name=TextEditingController(),phone=TextEditingController();bool loading=true,saving=false,editing=false,uploadingAvatar=false;String? error,avatarUrl,customerCode;
  @override void initState(){super.initState();_load();}
  @override void dispose(){name.dispose();phone.dispose();super.dispose();}
  Future<void> _load()async{try{final user=Supabase.instance.client.auth.currentUser;if(user==null)throw Exception('Sign in required.');final row=await Supabase.instance.client.from('profiles').select('full_name,phone,avatar_url,customer_code').eq('id',user.id).maybeSingle();name.text=(row?['full_name']??user.userMetadata?['full_name']??'').toString();phone.text=(row?['phone']??'').toString();avatarUrl=row?['avatar_url']?.toString();customerCode=row?['customer_code']?.toString();}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
  Future<void> _pickAvatar()async{
    final user=Supabase.instance.client.auth.currentUser;if(user==null)return;
    try{
      final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85,maxWidth:1200,maxHeight:1200);
      if(picked==null)return;
      setState(()=>uploadingAvatar=true);
      final bytes=await picked.readAsBytes();
      final ext=picked.name.toLowerCase().endsWith('.png')?'png':picked.name.toLowerCase().endsWith('.webp')?'webp':'jpg';
      final path='${user.id}/avatar.$ext';
      final contentType=ext=='png'?'image/png':ext=='webp'?'image/webp':'image/jpeg';
      await Supabase.instance.client.storage.from('profile-avatars').uploadBinary(path,bytes,fileOptions:FileOptions(contentType:contentType,upsert:true));
      final url=Supabase.instance.client.storage.from('profile-avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'avatar_url':'$url?v=${DateTime.now().millisecondsSinceEpoch}','updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',user.id);
      if(mounted)setState(()=>avatarUrl='$url?v=${DateTime.now().millisecondsSinceEpoch}');
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Profile photo upload failed: $e')));}
    finally{if(mounted)setState(()=>uploadingAvatar=false);}
  }
  Widget _profileValue(String label,String value)=>Padding(padding:const EdgeInsets.only(bottom:14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
    const SizedBox(height:4),Text(value.isEmpty?'Not added':value,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w600)),
  ]));
  Future<void> _save()async{final user=Supabase.instance.client.auth.currentUser;if(user==null)return;setState(()=>saving=true);try{await Supabase.instance.client.from('profiles').update({'full_name':name.text.trim(),'phone':phone.text.trim(),'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',user.id);if(!mounted)return;ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Profile updated successfully.')));Navigator.pop(context);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Profile update failed: $e')));}finally{if(mounted)setState(()=>saving=false);}}
  @override Widget build(BuildContext context){final user=Supabase.instance.client.auth.currentUser;return Scaffold(appBar:AppBar(title:const Text('Profile details')),body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(18),children:[
    Center(child:Column(children:[
      CircleAvatar(radius:48,backgroundImage:avatarUrl!=null&&avatarUrl!.isNotEmpty?NetworkImage(avatarUrl!):null,child:avatarUrl==null||avatarUrl!.isEmpty?Text((name.text.isEmpty?(user?.email??'U').substring(0,1):name.text.substring(0,1)).toUpperCase(),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w800)):null),
    ])),
    const SizedBox(height:18),Text('Email',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),const SizedBox(height:5),Text(user?.email??'—',style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700)),
    const SizedBox(height:18),
    if(!editing)...[
      _profileValue('Customer ID',customerCode??'Not Assigned'),
      _profileValue('Full name',name.text),
      _profileValue('Phone number',phone.text.isEmpty?'Not added':phone.text),
      const SizedBox(height:20),
      SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()=>setState(()=>editing=true),icon:const Icon(Icons.edit_outlined),label:const Text('Edit profile'))),
      const SizedBox(height:8),
      TextButton.icon(onPressed:uploadingAvatar?null:_pickAvatar,icon:uploadingAvatar?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.add_a_photo_outlined),label:Text(uploadingAvatar?'Uploading photo…':(avatarUrl==null||avatarUrl!.isEmpty?'Add profile photo':'Change profile photo'))),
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
    padding:const EdgeInsets.all(16),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:.62),itemCount:products.length,
    itemBuilder:(context,index){final p=products[index];return Card(clipBehavior:Clip.antiAlias,child:InkWell(
      onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>onAdd(p)))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:Stack(children:[
          Positioned.fill(child:Container(width:double.infinity,color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,child:p.imageUrl==null?Text(p.emoji,style:const TextStyle(fontSize:48)):Image.network(p.imageUrl!,fit:BoxFit.cover,width:double.infinity,errorBuilder:(_,__,___)=>Text(p.emoji,style:const TextStyle(fontSize:48))))),
          Positioned(top:3,right:3,child:_ProductFavoriteButton(product:p)),
        ])),
        Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(p.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
          if(p.sellerName!=null||p.sellerLogoUrl!=null)Padding(padding:const EdgeInsets.only(top:4,bottom:3),child:Row(children:[
            CircleAvatar(radius:9,backgroundImage:(p.sellerLogoUrl?.isNotEmpty??false)?NetworkImage(p.sellerLogoUrl!):null,child:(p.sellerLogoUrl?.isNotEmpty??false)?null:const Icon(Icons.storefront,size:11)),
            const SizedBox(width:5),Expanded(child:Text(p.sellerName??'Seller',maxLines:1,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.bodySmall)),
          ])),
          const SizedBox(height:4),
          _ProductPriceBlock(product:p,compact:true),
          const SizedBox(height:6),
          _ProductRatingInline(product:p),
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
class _CustomerAddressesPageState extends State<_CustomerAddressesPage> {
  final db = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> rows = [];

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    try {
      final user = db.auth.currentUser!;
      final result = await db.from('customer_addresses').select('*')
          .eq('user_id', user.id).order('is_default', ascending: false).order('created_at', ascending: false);
      if (mounted) setState(() => rows = List<Map<String, dynamic>>.from(result));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address load failed: $error')));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    final label = TextEditingController(text: row?['label']?.toString() ?? 'Home');
    final name = TextEditingController(text: row?['recipient_name']?.toString() ?? '');
    final phone = TextEditingController(text: row?['phone']?.toString() ?? '');
    final line1 = TextEditingController(text: row?['address_line1']?.toString() ?? '');
    final line2 = TextEditingController(text: row?['address_line2']?.toString() ?? '');
    final landmark = TextEditingController(text: row?['landmark']?.toString() ?? '');
    final city = TextEditingController(text: row?['city']?.toString() ?? '');
    final district = TextEditingController(text: row?['district']?.toString() ?? '');
    final state = TextEditingController(text: row?['state']?.toString() ?? '');
    final pincode = TextEditingController(text: row?['pincode']?.toString() ?? '');
    String countryName = (row?['country_name'] ?? 'India').toString();
    String countryCode = (row?['country_code'] ?? 'IN').toString();
    String phoneCountryCode = (row?['phone_country_code'] ?? '91').toString();
    bool isDefault = row?['is_default'] == true || rows.isEmpty;

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final fields = <(String, TextEditingController)>[
              ('Label (Home / Work)', label), ('Full name', name),
              ('Mobile Number (Without Country Code)', phone),
              ('House / Street / Village', line1), ('Area / Address Line 2', line2),
              ('Landmark', landmark), ('City', city), ('District / Region', district),
              ('State / Province', state), ('Postal / ZIP Code', pincode),
            ];
            return AlertDialog(
              title: Text(row == null ? 'Add address' : 'Edit address'),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => showCountryPicker(
                          context: dialogContext,
                          showPhoneCode: true,
                          onSelect: (country) => setDialogState(() {
                            countryName = country.name;
                            countryCode = country.countryCode;
                            phoneCountryCode = country.phoneCode;
                          }),
                        ),
                        child: InputDecorator(
                          decoration: const InputDecoration(labelText: 'Country', border: OutlineInputBorder()),
                          child: Row(children: [
                            Expanded(child: Text(countryName)),
                            Text('+ $phoneCountryCode', style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(width: 6), const Icon(Icons.arrow_drop_down),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final field in fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: TextField(
                            controller: field.$2,
                            keyboardType: field.$1.contains('Mobile') || field.$1.contains('PIN')
                                ? TextInputType.phone : TextInputType.text,
                            decoration: InputDecoration(labelText: field.$1, border: const OutlineInputBorder()),
                          ),
                        ),
                      CheckboxListTile(
                        value: isDefault,
                        onChanged: (value) => setDialogState(() => isDefault = value ?? false),
                        title: const Text('Make default address'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                FilledButton(
                  onPressed: () {
                    final validPhone = RegExp(r'^[0-9]{6,15}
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(),
        'country_name': countryName, 'country_code': countryCode,
        'phone_country_code': phoneCountryCode, 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString() + ', ' +
                  (address['country_name'] ?? 'India').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(phone.text.trim());
                    final validPin = pincode.text.trim().isNotEmpty &&
                      (countryCode != 'IN' || RegExp(r'^[0-9]{6}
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(), 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(pincode.text.trim()));
                    if (name.text.trim().isEmpty || !validPhone || line1.text.trim().isEmpty ||
                        city.text.trim().isEmpty || state.text.trim().isEmpty || !validPin || countryCode.isEmpty) {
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(), 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(pin.text.trim()));
              if(checkoutCountryCode!='IN'&&paymentMethod=='cod')paymentMethod='razorpay';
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
      final session=db.auth.currentSession;if(session==null)throw Exception('Sign in again before checking delivery rates.');
      final rateResponse=await http.post(Uri.parse('$supabaseUrl/functions/v1/shiprocket-rate-quote'),headers:{'Authorization':'Bearer ${session.accessToken}','apikey':supabasePublishableKey,'Content-Type':'application/json'},body:jsonEncode({'delivery_pincode':snapshot['pincode'],'payment_method':result['payment']}));
      final rateBody=jsonDecode(rateResponse.body) as Map<String,dynamic>;
      if(rateResponse.statusCode<200||rateResponse.statusCode>=300)throw Exception(rateBody['error']?.toString()??'Could not calculate delivery charge.');
      final rates=rateBody['rates'] is List?rateBody['rates'] as List:[];
      final subtotal=rows.fold<double>(0,(sum,row){final p=row['products'] is Map?row['products'] as Map:{};return sum+(((p['price'] as num? ?? 0)*(row['quantity'] as num? ?? 0)).toDouble());});
      final accepted=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Free Delivery'),content:SizedBox(width:420,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        for(final item in rates)if(item is Map)Padding(padding:const EdgeInsets.only(bottom:9),child:Text('${item['store_name']??'Seller'} • Free Delivery',style:const TextStyle(fontSize:13))),
        const Divider(),Text('Items Subtotal: ₹${subtotal.toStringAsFixed(2)}'),
        const Text('Delivery Charge: FREE',style:TextStyle(fontWeight:FontWeight.w700)),
        const SizedBox(height:8),Text('You Pay: ₹${subtotal.toStringAsFixed(2)}',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),const Text('Delivery Charges Are Paid By The Seller.',style:TextStyle(fontSize:11)),
      ]))),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Confirm Order'))]));
      if(accepted!=true)return;
      final orderId=await db.rpc('place_order_from_cart_with_delivery',params:{'p_delivery_address':snapshot,'p_payment_method':result['payment'],'p_delivery_quote':rateBody});
      _refresh();
      if(result['payment']=='cod'){
        await _autoBookDelivery(orderId.toString());
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('COD Order Placed: $orderId')));
      }else{await _startRazorpayPayment(orderId.toString(),addressData['phone'].toString());}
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
      'name': 'Workly Mart',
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
        if (snap.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Cart unavailable', subtitle: 'Please Try Again Later.');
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
              return Card(elevation:0,clipBehavior:Clip.antiAlias,
                shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16),
                  side:BorderSide(color:Theme.of(context).colorScheme.outlineVariant)),
                child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[
                  ClipRRect(borderRadius:BorderRadius.circular(12),child:SizedBox(width:88,height:92,
                    child:(p['image_paths'] is List&&(p['image_paths'] as List).isNotEmpty)
                      ?Image.network((p['image_paths'] as List).first.toString(),fit:BoxFit.cover,
                        errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,
                          child:const Icon(Icons.image_not_supported_outlined,size:30)))
                      :Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,
                        child:const Icon(Icons.shopping_bag_outlined,size:30)))),
                  const SizedBox(width:12),
                  Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                    Text(p['name']?.toString()??'Product',maxLines:2,overflow:TextOverflow.ellipsis,
                      style:const TextStyle(fontWeight:FontWeight.w800,fontSize:14)),
                    const SizedBox(height:5),
                    Text('₹${p['price']??0} / ${p['unit']??'unit'}',
                      style:const TextStyle(fontWeight:FontWeight.w900,color:Color(0xFF176B3A))),
                    const SizedBox(height:8),
                    Row(children:[
                      IconButton(visualDensity:VisualDensity.compact,onPressed:()=>_changeQuantity(row['id'].toString(),q-1),
                        icon:const Icon(Icons.remove_circle_outline)),
                      Text(q.toString(),style:const TextStyle(fontWeight:FontWeight.w800)),
                      IconButton(visualDensity:VisualDensity.compact,onPressed:()=>_changeQuantity(row['id'].toString(),q+1),
                        icon:const Icon(Icons.add_circle_outline)),
                    ]),
                  ])),
                ])));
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
        Text(registering ? 'Create your account' : 'Welcome to Workly Mart',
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
          child: Text(registering ? 'Already have an account? Sign in' : 'New to Workly Mart? Create account'),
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

Future<void> _createOrderRefundRequest(BuildContext context,String orderId) async {
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Request Refund'),content:TextField(controller:reason,maxLines:3,decoration:const InputDecoration(labelText:'Refund Reason',hintText:'Describe the issue')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;
  if(reason.text.trim().length<5)throw Exception('Enter a refund reason with at least 5 characters.');
  await Supabase.instance.client.rpc('request_order_refund',params:{'p_order_id':orderId,'p_reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Refund Request Submitted. Admin Review Is Pending.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Request Failed: $e')));}
 finally{reason.dispose();}
}

class _OrdersPage extends StatelessWidget {
  const _OrdersPage();

  String _title(dynamic value) => (value ?? 'Pending').toString().replaceAll('_', ' ')
      .split(' ').map((v) => v.isEmpty ? v : '${v[0].toUpperCase()}${v.substring(1)}').join(' ');

  String _date(dynamic value) {
    final d = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (d == null) return 'Date Not Available';
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${m[d.month-1]} ${d.year} • ${h}:${d.minute.toString().padLeft(2,'0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'Your Orders', subtitle: 'Sign In To View Your Purchases.');
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Supabase.instance.client.from('orders').select(
        'id,status,subtotal,delivery_fee,total_amount,created_at,payment_status,payment_method,delivery_address,'
        'order_items(id,product_id,seller_id,quantity,unit_price,products(id,name,unit,image_paths),seller_profiles(store_name)),'
        'seller_order_fulfillments(status,seller_profiles(store_name)),'
        'delivery_assignments(id,status,proof_note,delivery_partner_profiles(full_name,phone)),'
        'return_requests(id,status),order_refund_requests(id,status,requested_amount,created_at),customer_order_cancellation_requests(id,status),shiprocket_shipments(id,awb_code,courier_name,tracking_url,current_status,etd,delivered_at),shiprocket_returns(id,seller_id,awb_code,courier_name,status,current_status,tracking_url,return_reason)'
      ).order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Orders Unavailable', subtitle: 'Please Try Again Later.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'No Orders Yet', subtitle: 'Your Purchases Will Appear Here.');
        return ListView.separated(
          padding: const EdgeInsets.all(14), itemCount: rows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final row = rows[index];
            final items = row['order_items'] is List ? row['order_items'] as List : <dynamic>[];
            final first = items.isNotEmpty && items.first is Map ? items.first as Map : <String,dynamic>{};
            final product = first['products'] is Map ? first['products'] as Map : <String,dynamic>{};
            final paths = product['image_paths'];
            final image = paths is List && paths.isNotEmpty ? paths.first?.toString() : null;
            final shipments = row['shiprocket_shipments'] as List? ?? [];
            final delivery = row['delivery_assignments'] as List? ?? [];
            final tracking = shipments.isNotEmpty
              ? _title((shipments.first as Map)['current_status'] ?? 'Shipment Created')
              : delivery.isNotEmpty ? 'Delivery ${_title((delivery.first as Map)['status'])}' : 'Delivery Tracking Not Available Yet';
            return Card(clipBehavior: Clip.antiAlias, child: InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _OrderDetailsPage(order: row))),
              child: Padding(padding: const EdgeInsets.all(13), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('Order #${row['id'].toString().substring(0,8)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Chip(label: Text(_title(row['status']), style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  ClipRRect(borderRadius: BorderRadius.circular(11), child: SizedBox(width: 88,height: 88, child: image == null || image.isEmpty
                    ? Container(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.agriculture_outlined,size:34))
                    : Image.network(image,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.image_not_supported_outlined))))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(product['name']?.toString() ?? (items.length > 1 ? '${items.length} Products' : 'Product'), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800,fontSize:15)),
                    if (first.isNotEmpty) Text('Qty: ${first['quantity']} ${product['unit'] ?? ''}',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                    if (items.length > 1) Text('+ ${items.length-1} More Item(s)',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                    const SizedBox(height:5),
                    Text(_date(row['created_at']),style:TextStyle(fontSize:11,color:Theme.of(context).colorScheme.onSurfaceVariant)),
                  ])),
                  Text('₹${((row['total_amount'] as num?)??(row['subtotal'] as num?)??0).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900)),
                ]),
                const SizedBox(height: 11), const Divider(height: 1), const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.local_shipping_outlined,size:18,color:Theme.of(context).colorScheme.primary),
                  const SizedBox(width:7), Expanded(child:Text(tracking,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant))),
                  Text('View Details',style:TextStyle(color:Theme.of(context).colorScheme.primary,fontWeight:FontWeight.w800,fontSize:12)),
                  Icon(Icons.chevron_right,color:Theme.of(context).colorScheme.primary,size:18),
                ]),
              ])),
            ));
          },
        );
      },
    );
  }
}

class _OrderItemReview extends StatefulWidget{
 const _OrderItemReview({required this.orderItem,required this.orderStatus});final Map<String,dynamic> orderItem;final String orderStatus;
 @override State<_OrderItemReview> createState()=>_OrderItemReviewState();
}
class _OrderItemReviewState extends State<_OrderItemReview>{
 final controller=TextEditingController();int rating=5;bool loading=true,saving=false,editing=false;Map<String,dynamic>? existing;
 @override void initState(){super.initState();_load();}@override void dispose(){controller.dispose();super.dispose();}
 Future<void> _load()async{final user=Supabase.instance.client.auth.currentUser;final id=widget.orderItem['id']?.toString();if(user==null||id==null||widget.orderStatus!='delivered'){if(mounted)setState(()=>loading=false);return;}
  try{final row=await Supabase.instance.client.from('product_reviews').select('id,rating,review_text').eq('order_item_id',id).eq('customer_id',user.id).maybeSingle();if(mounted)setState((){existing=row;if(row!=null){rating=(row['rating'] as num).toInt();controller.text=row['review_text']?.toString()??'';}loading=false;});}catch(_){if(mounted)setState(()=>loading=false);}}
 Future<void> _save()async{final user=Supabase.instance.client.auth.currentUser;final product=widget.orderItem['product_id']?.toString(),item=widget.orderItem['id']?.toString();if(user==null||product==null||item==null)return;if(controller.text.trim().isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Write A Short Review First.')));return;}setState(()=>saving=true);
  try{await Supabase.instance.client.from('product_reviews').upsert({'order_item_id':item,'product_id':product,'customer_id':user.id,'rating':rating,'review_text':controller.text.trim()},onConflict:'order_item_id');await _load();if(mounted){setState(()=>editing=false);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Review Saved.')));}}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Review Could Not Be Saved: $e')));}finally{if(mounted)setState(()=>saving=false);}}
 @override Widget build(BuildContext context){final p=widget.orderItem['products'] is Map?widget.orderItem['products'] as Map:<String,dynamic>{};return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Text(p['name']?.toString()??'Product',style:const TextStyle(fontWeight:FontWeight.w800)),
  if(loading)const LinearProgressIndicator() else if(existing!=null&&!editing)...[
   Row(children:[...List.generate(5,(i)=>Icon(i<rating?Icons.star:Icons.star_border,color:const Color(0xFFFFB300),size:19)),const SizedBox(width:8),const Text('Your Review')]),Text(controller.text),
   Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:()=>setState(()=>editing=true),icon:const Icon(Icons.edit_outlined,size:17),label:const Text('Edit Review'))),
  ]else...[
   const Text('Rate This Delivered Product'),Row(children:List.generate(5,(i)=>IconButton(onPressed:()=>setState(()=>rating=i+1),visualDensity:VisualDensity.compact,icon:Icon(i<rating?Icons.star:Icons.star_border,color:const Color(0xFFFFB300))))),
   TextField(controller:controller,maxLines:3,decoration:const InputDecoration(hintText:'Share Your Experience',border:OutlineInputBorder())),
   const SizedBox(height:8),SizedBox(width:double.infinity,child:FilledButton(onPressed:saving?null:_save,child:Text(saving?'Saving...':existing==null?'Submit Review':'Save Changes'))),
  ],
 ])));}
}
class _OrderDetailsPage extends StatelessWidget {
  const _OrderDetailsPage({required this.order});
  final Map<String,dynamic> order;

  String _title(dynamic v) => (v ?? 'Pending').toString().replaceAll('_',' ').split(' ')
      .map((x)=>x.isEmpty?x:'${x[0].toUpperCase()}${x.substring(1)}').join(' ');
  String _date(dynamic v) {
    final d=DateTime.tryParse(v?.toString()??'')?.toLocal();
    if(d==null)return 'Not Available';
    const m=['January','February','March','April','May','June','July','August','September','October','November','December'];
    final h=d.hour%12==0?12:d.hour%12;
    return '${d.day} ${m[d.month-1]} ${d.year} • ${h}:${d.minute.toString().padLeft(2,'0')} ${d.hour>=12?'PM':'AM'}';
  }
  Widget _section(BuildContext c,String title,Widget child)=>Card(child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(title,style:TextStyle(fontSize:16,fontWeight:FontWeight.w900,color:Theme.of(c).colorScheme.primary)),
    const SizedBox(height:12),child,
  ])));
  Widget _line(BuildContext c,String label,String value)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
    SizedBox(width:112,child:Text(label,style:TextStyle(fontSize:12,color:Theme.of(c).colorScheme.onSurfaceVariant))),
    Expanded(child:Text(value.isEmpty?'Not Available':value,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600))),
  ]));

  @override Widget build(BuildContext context) {
    final items=order['order_items'] is List?order['order_items'] as List:<dynamic>[];
    final address=order['delivery_address'] is Map?order['delivery_address'] as Map:<String,dynamic>{};
    final sellers=order['seller_order_fulfillments'] as List? ?? [];
    final shipments=order['shiprocket_shipments'] as List? ?? [];
    final assignments=order['delivery_assignments'] as List? ?? [];
    final returns=order['return_requests'] as List? ?? [];
    final cancellations=order['customer_order_cancellation_requests'] as List? ?? [];
    final refundRequests=order['order_refund_requests'] as List? ?? [];
    final shiprocketReturns=order['shiprocket_returns'] as List? ?? [];
    final returnSellers=<String, String>{};
    for(final raw in items) { if(raw is Map && raw['seller_id']!=null) { final seller=raw['seller_profiles'] is Map ? raw['seller_profiles'] as Map : <String,dynamic>{}; returnSellers[raw['seller_id'].toString()]=(seller['store_name']??'Seller').toString(); } }
    final deliveryTimes=shipments.map((s)=>s is Map?DateTime.tryParse(s['delivered_at']?.toString()??''):null).whereType<DateTime>().toList();
    final latestDelivery=deliveryTimes.isEmpty?null:deliveryTimes.reduce((a,b)=>a.isAfter(b)?a:b);
    final refundWindowOpen=latestDelivery!=null&&DateTime.now().isBefore(latestDelivery.add(const Duration(hours:24)));
    final total=(order['subtotal'] as num?)?.toDouble()??0;
    final addressLine=[address['address_line1'],address['address_line2'],address['landmark']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', ');
    final cityLine=[address['city'],address['district'],address['state'],address['pincode']].where((v)=>v!=null&&v.toString().trim().isNotEmpty).join(', ');
    return Scaffold(appBar:AppBar(title:const Text('Order Details')),body:ListView(padding:const EdgeInsets.fromLTRB(14,12,14,28),children:[
      _section(context,'Order Summary',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Order #${order['id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:18)),
        const SizedBox(height:8),
        _line(context,'Order Date',_date(order['created_at'])),
        _line(context,'Order Status',_title(order['status'])),
        _line(context,'Payment Method',_title(order['payment_method'])),
        _line(context,'Payment Status',_title(order['payment_status'])),
      ])),
      _section(context,'Products (${items.length})',Column(children:[
        for(final raw in items) if(raw is Map) Builder(builder:(context){
          final p=raw['products'] is Map?raw['products'] as Map:<String,dynamic>{};
          final paths=p['image_paths'];final image=paths is List&&paths.isNotEmpty?paths.first?.toString():null;
          final qty=(raw['quantity'] as num?)?.toDouble()??0;final price=(raw['unit_price'] as num?)?.toDouble()??0;
          return Padding(padding:const EdgeInsets.only(bottom:13),child:Row(children:[
            ClipRRect(borderRadius:BorderRadius.circular(10),child:SizedBox(width:76,height:76,child:image==null||image.isEmpty
              ?Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.agriculture_outlined))
              :Image.network(image,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.image_not_supported_outlined))))),
            const SizedBox(width:11),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(p['name']?.toString()??'Product',style:const TextStyle(fontWeight:FontWeight.w800)),
              Text('Qty: ${qty.toStringAsFixed(qty%1==0?0:2)} ${p['unit']??''}',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
              Text('₹${price.toStringAsFixed(2)} / Unit',style:TextStyle(fontSize:12,color:Theme.of(context).colorScheme.onSurfaceVariant)),
            ])),Text('₹${(qty*price).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900)),
          ]));
        }),
      ])),
      if(order['status']=='delivered') _section(context,'Product Reviews',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        for(final raw in items) if(raw is Map) _OrderItemReview(orderItem:Map<String,dynamic>.from(raw),orderStatus:order['status']?.toString()??''),
      ])),
      _section(context,'Delivery Address',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _line(context,'Name',address['recipient_name']?.toString()??''),
        _line(context,'Phone',address['phone']?.toString()??''),
        _line(context,'Address',addressLine),_line(context,'City',cityLine),
        if(address['is_test_order']==true) const Text('TEST ORDER • DO NOT SHIP',style:TextStyle(color:Colors.orange,fontWeight:FontWeight.w900)),
      ])),
      _section(context,'Delivery Tracking',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _line(context,'Order Status',_title(order['status'])),
        if(shipments.isEmpty) const Text('Tracking Will Appear After The Seller Or Admin Creates A Delivery Shipment.'),
        for(final raw in shipments) if(raw is Map)...[
          _line(context,'Courier',raw['courier_name']?.toString()??'Courier Pending'),
          _line(context,'AWB Number',raw['awb_code']?.toString()??'Not Assigned'),
          _line(context,'Delivery Status',_title(raw['current_status'])),
          if(raw['etd']!=null)_line(context,'Expected Delivery',_date(raw['etd'])),
          if(raw['tracking_url']!=null&&raw['tracking_url'].toString().isNotEmpty)
            Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:()=>launchUrl(Uri.parse(raw['tracking_url'].toString()),mode:LaunchMode.externalApplication),icon:const Icon(Icons.open_in_new),label:const Text('Open Delivery Tracking'))),
        ],
        for(final raw in assignments) if(raw is Map)...[
          _line(context,'Delivery Partner',((raw['delivery_partner_profiles'] as Map?)?['full_name']??'Not Assigned').toString()),
          _line(context,'Partner Status',_title(raw['status'])),
          if(raw['proof_note']!=null)_line(context,'Delivery Note',raw['proof_note'].toString()),
        ],
      ])),
      _section(context,'Seller Updates',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(sellers.isEmpty)const Text('Seller Has Not Updated This Order Yet.'),
        for(final raw in sellers) if(raw is Map)_line(context,((raw['seller_profiles'] as Map?)?['store_name']??'Seller').toString(),_title(raw['status'])),
      ])),
      _section(context,'Price Details',Column(children:[
        _line(context,'Items Subtotal','₹${total.toStringAsFixed(2)}'),
        _line(context,'Delivery Charge',((order['delivery_fee'] as num?)??0)<=0?'FREE':'₹${((order['delivery_fee'] as num?)??0).toStringAsFixed(2)}'),const Divider(),
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Total Amount',style:TextStyle(fontWeight:FontWeight.w900,fontSize:15)),Text('₹${((order['total_amount'] as num?)??total).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17))]),
      ])),
      if(refundRequests.isNotEmpty)_section(context,'Refund Request',Column(children:[for(final raw in refundRequests)if(raw is Map)_line(context,'Refund Status',_title(raw['status']))])),
      if(order['status']=='delivered')_section(context,'Shiprocket Reverse Pickup',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Choose A Return Reason And Confirm The Live Courier Charge Before Booking Reverse Pickup.'),
        for(final entry in returnSellers.entries) ...[
          Builder(builder:(context){
            Map? existing;
            for(final raw in shiprocketReturns) { if(raw is Map && raw['seller_id']?.toString()==entry.key) { existing=raw; break; } }
            if(existing!=null) return ListTile(
              contentPadding:EdgeInsets.zero,
              title:Text(entry.value,style:const TextStyle(fontWeight:FontWeight.w800)),
              subtitle:Text('Return: '+(existing['current_status']??existing['status']??'Processing').toString()+' • AWB: '+(existing['awb_code']??'Pending').toString()),
              trailing:existing['tracking_url']!=null?IconButton(onPressed:()=>launchUrl(Uri.parse(existing!['tracking_url'].toString()),mode:LaunchMode.externalApplication),icon:const Icon(Icons.open_in_new)):null,
            );
            return ShiprocketReversePickupButton(orderId:order['id'].toString(),sellerId:entry.key,sellerName:entry.value);
          }),
        ],
      ])),
      if(returns.isNotEmpty)_section(context,'Return / Refund',Column(children:[
        for(final raw in returns)if(raw is Map)_line(context,'Return Status',_title(raw['status'])),
      ])),
      if(order['status']=='delivered'&&refundWindowOpen&&refundRequests.isEmpty)FilledButton.icon(onPressed:()=>_createOrderRefundRequest(context,order['id'].toString()),icon:const Icon(Icons.currency_rupee),label:const Text('Request Refund (24 Hours)')),
      if(refundRequests.isNotEmpty)const Text('Refund Requests Can Be Submitted Within 24 Hours After Delivery. Approved Refunds Are Sent Back To Your Original Payment Method Through Razorpay.'),
      if(cancellations.isNotEmpty)_section(context,'Cancellation Request',Text('Status: ${(cancellations.first as Map)['status']}')),
      if((order['status']=='pending'||order['status']=='confirmed')&&cancellations.isEmpty)OutlinedButton.icon(onPressed:()=>_createCancellationRequest(context,order['id'].toString()),icon:const Icon(Icons.cancel_outlined),label:const Text('Request Order Cancellation')),
    ]));
  }
}

// Kept as a dedicated tracking screen for order-detail navigation.
// ignore: unused_element
class _ShiprocketTrackingPage extends StatelessWidget {
  const _ShiprocketTrackingPage({required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final db = Supabase.instance.client;
    return Scaffold(
      appBar: AppBar(title: const Text('Track Order')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: db.from('shiprocket_shipments').select().eq('order_id', orderId).order('created_at'),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Tracking details are not available yet.'));
          }
          final shipments = snapshot.data ?? [];
          if (shipments.isEmpty) {
            return const Center(child: Text('Delivery Shipment Has Not Been Created Yet.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                shipments.length > 1 ? 'Seller-wise parcel tracking' : 'Parcel tracking',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(shipments.length.toString() + ' parcel(s) in this order'),
              const SizedBox(height: 12),
              for (final shipment in shipments)
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shipment['courier_name']?.toString() ?? 'Delivery Partner',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 4),
                        Text('AWB: ' + (shipment['awb_code']?.toString() ?? 'Pending')),
                        Text('Current status: ' + (shipment['current_status']?.toString() ?? 'Order received')),
                        if (shipment['tracking_url'] != null)
                          TextButton.icon(
                            onPressed: () => launchUrl(
                              Uri.parse(shipment['tracking_url'].toString()),
                              mode: LaunchMode.externalApplication,
                            ),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Track Delivery'),
                          ),
                        const Divider(),
                        const Text('Courier updates', style: TextStyle(fontWeight: FontWeight.w800)),
                        FutureBuilder<List<Map<String, dynamic>>>(
                          future: db.from('shiprocket_tracking_events')
                              .select().eq('shipment_id', shipment['id']).order('event_time'),
                          builder: (context, eventsSnapshot) {
                            if (eventsSnapshot.connectionState == ConnectionState.waiting) {
                              return const Padding(
                                padding: EdgeInsets.all(12),
                                child: Center(child: CircularProgressIndicator()),
                              );
                            }
                            final events = eventsSnapshot.data ?? [];
                            if (events.isEmpty) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text('Delivery Updates Will Appear Here As The Parcel Moves.'),
                              );
                            }
                            return Column(
                              children: [
                                for (final event in events)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.radio_button_checked),
                                    title: Text(event['status']?.toString() ?? 'Update'),
                                    subtitle: Text(
                                      [
                                        event['location'],
                                        event['remarks'],
                                        event['event_time'],
                                      ].where((value) => value != null && value.toString().isNotEmpty).join(' • '),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.onSignIn,required this.onOrdersTap});
  final VoidCallback onSignIn;
  final VoidCallback onOrdersTap;
  @override Widget build(BuildContext context) {
    final user=supabaseConfigured?Supabase.instance.client.auth.currentUser:null;
    if(user==null)return Scaffold(appBar:AppBar(title:const Text('More')),body:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const CircleAvatar(radius:34,child:Icon(Icons.person_outline,size:36)),const SizedBox(height:12),
      const Text('Welcome to WORKLY FARM',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
      const SizedBox(height:8),const Text('Sign in to view your profile, orders and seller tools.',textAlign:TextAlign.center),
      const SizedBox(height:18),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:onSignIn,icon:const Icon(Icons.login),label:const Text('Sign in / Register'))),
    ]))));
    return _MoreAccountHub(user:user,onOrdersTap:onOrdersTap);
  }
}
class _MoreAccountHub extends StatefulWidget {
  const _MoreAccountHub({required this.user,required this.onOrdersTap});
  final User user;
  final VoidCallback onOrdersTap;
  @override State<_MoreAccountHub> createState()=>_MoreAccountHubState();
}
class _MoreAccountHubState extends State<_MoreAccountHub>{
  Map<String,dynamic>? profile;bool loading=true;
  @override void initState(){super.initState();_load();}
  Future<void> _load()async{try{profile=await Supabase.instance.client.from('profiles').select('full_name,phone,role,avatar_url').eq('id',widget.user.id).maybeSingle();}catch(_){}if(mounted)setState(()=>loading=false);}
  Future<void> _openProfile()async{await Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _ProfileDetailsPage()));await _load();}
  Widget _option(IconData icon,String label,VoidCallback tap)=>Card(margin:const EdgeInsets.only(bottom:9),clipBehavior:Clip.antiAlias,child:ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:4),leading:Icon(icon,color:Theme.of(context).colorScheme.primary),title:Text(label,style:const TextStyle(fontWeight:FontWeight.w700)),trailing:const Icon(Icons.chevron_right),onTap:tap));
  @override Widget build(BuildContext context){
    final name=(profile?['full_name']??widget.user.userMetadata?['full_name']??'').toString();
    final avatar=(profile?['avatar_url']??widget.user.userMetadata?['avatar_url']??widget.user.userMetadata?['picture'])?.toString();
    final isOwner=widget.user.email?.toLowerCase()=='gohilvishal7600@gmail.com'&&profile?['role']=='admin';
    return Scaffold(appBar:AppBar(title:const Text('More')),body:ListView(padding:const EdgeInsets.all(16),children:[
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[
        CircleAvatar(radius:29,backgroundImage:avatar!=null&&avatar.isNotEmpty?NetworkImage(avatar):null,child:avatar==null||avatar.isEmpty?const Icon(Icons.person,size:30):null),
        const SizedBox(width:13),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(loading?'Loading profile…':(name.isEmpty?'Your profile':name),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:3),Text(widget.user.email??'',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
        ])),
      ]))),
      const SizedBox(height:12),
      _option(Icons.person_outline,'View / Edit profile',_openProfile),
      _option(Icons.location_on_outlined,'Manage Addresses',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CustomerAddressesPage()))),
      _option(Icons.insights_outlined,'Performance',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const CustomerTrustPage()))),
      _option(Icons.receipt_long_outlined,'My orders',widget.onOrdersTap),
      _option(Icons.storefront_outlined,'Sell on WORKLY FARM',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SellerPortalPage()))),
      if(isOwner)...[
        _option(Icons.admin_panel_settings_outlined,'Admin moderation',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const FarmAdminPage()))),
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
  final name=TextEditingController(),phone=TextEditingController();bool loading=true,saving=false,editing=false,uploadingAvatar=false;String? error,avatarUrl,customerCode;
  @override void initState(){super.initState();_load();}
  @override void dispose(){name.dispose();phone.dispose();super.dispose();}
  Future<void> _load()async{try{final user=Supabase.instance.client.auth.currentUser;if(user==null)throw Exception('Sign in required.');final row=await Supabase.instance.client.from('profiles').select('full_name,phone,avatar_url,customer_code').eq('id',user.id).maybeSingle();name.text=(row?['full_name']??user.userMetadata?['full_name']??'').toString();phone.text=(row?['phone']??'').toString();avatarUrl=row?['avatar_url']?.toString();customerCode=row?['customer_code']?.toString();}catch(e){error=e.toString();}if(mounted)setState(()=>loading=false);}
  Future<void> _pickAvatar()async{
    final user=Supabase.instance.client.auth.currentUser;if(user==null)return;
    try{
      final picked=await ImagePicker().pickImage(source:ImageSource.gallery,imageQuality:85,maxWidth:1200,maxHeight:1200);
      if(picked==null)return;
      setState(()=>uploadingAvatar=true);
      final bytes=await picked.readAsBytes();
      final ext=picked.name.toLowerCase().endsWith('.png')?'png':picked.name.toLowerCase().endsWith('.webp')?'webp':'jpg';
      final path='${user.id}/avatar.$ext';
      final contentType=ext=='png'?'image/png':ext=='webp'?'image/webp':'image/jpeg';
      await Supabase.instance.client.storage.from('profile-avatars').uploadBinary(path,bytes,fileOptions:FileOptions(contentType:contentType,upsert:true));
      final url=Supabase.instance.client.storage.from('profile-avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'avatar_url':'$url?v=${DateTime.now().millisecondsSinceEpoch}','updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',user.id);
      if(mounted)setState(()=>avatarUrl='$url?v=${DateTime.now().millisecondsSinceEpoch}');
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Profile photo upload failed: $e')));}
    finally{if(mounted)setState(()=>uploadingAvatar=false);}
  }
  Widget _profileValue(String label,String value)=>Padding(padding:const EdgeInsets.only(bottom:14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),
    const SizedBox(height:4),Text(value.isEmpty?'Not added':value,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w600)),
  ]));
  Future<void> _save()async{final user=Supabase.instance.client.auth.currentUser;if(user==null)return;setState(()=>saving=true);try{await Supabase.instance.client.from('profiles').update({'full_name':name.text.trim(),'phone':phone.text.trim(),'updated_at':DateTime.now().toUtc().toIso8601String()}).eq('id',user.id);if(!mounted)return;ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Profile updated successfully.')));Navigator.pop(context);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Profile update failed: $e')));}finally{if(mounted)setState(()=>saving=false);}}
  @override Widget build(BuildContext context){final user=Supabase.instance.client.auth.currentUser;return Scaffold(appBar:AppBar(title:const Text('Profile details')),body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(18),children:[
    Center(child:Column(children:[
      CircleAvatar(radius:48,backgroundImage:avatarUrl!=null&&avatarUrl!.isNotEmpty?NetworkImage(avatarUrl!):null,child:avatarUrl==null||avatarUrl!.isEmpty?Text((name.text.isEmpty?(user?.email??'U').substring(0,1):name.text.substring(0,1)).toUpperCase(),style:const TextStyle(fontSize:28,fontWeight:FontWeight.w800)):null),
    ])),
    const SizedBox(height:18),Text('Email',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:12)),const SizedBox(height:5),Text(user?.email??'—',style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700)),
    const SizedBox(height:18),
    if(!editing)...[
      _profileValue('Customer ID',customerCode??'Not Assigned'),
      _profileValue('Full name',name.text),
      _profileValue('Phone number',phone.text.isEmpty?'Not added':phone.text),
      const SizedBox(height:20),
      SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:()=>setState(()=>editing=true),icon:const Icon(Icons.edit_outlined),label:const Text('Edit profile'))),
      const SizedBox(height:8),
      TextButton.icon(onPressed:uploadingAvatar?null:_pickAvatar,icon:uploadingAvatar?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.add_a_photo_outlined),label:Text(uploadingAvatar?'Uploading photo…':(avatarUrl==null||avatarUrl!.isEmpty?'Add profile photo':'Change profile photo'))),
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
    padding:const EdgeInsets.all(16),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:.62),itemCount:products.length,
    itemBuilder:(context,index){final p=products[index];return Card(clipBehavior:Clip.antiAlias,child:InkWell(
      onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>onAdd(p)))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:Stack(children:[
          Positioned.fill(child:Container(width:double.infinity,color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,child:p.imageUrl==null?Text(p.emoji,style:const TextStyle(fontSize:48)):Image.network(p.imageUrl!,fit:BoxFit.cover,width:double.infinity,errorBuilder:(_,__,___)=>Text(p.emoji,style:const TextStyle(fontSize:48))))),
          Positioned(top:3,right:3,child:_ProductFavoriteButton(product:p)),
        ])),
        Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(p.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12)),
          if(p.sellerName!=null||p.sellerLogoUrl!=null)Padding(padding:const EdgeInsets.only(top:4,bottom:3),child:Row(children:[
            CircleAvatar(radius:9,backgroundImage:(p.sellerLogoUrl?.isNotEmpty??false)?NetworkImage(p.sellerLogoUrl!):null,child:(p.sellerLogoUrl?.isNotEmpty??false)?null:const Icon(Icons.storefront,size:11)),
            const SizedBox(width:5),Expanded(child:Text(p.sellerName??'Seller',maxLines:1,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.bodySmall)),
          ])),
          const SizedBox(height:4),
          _ProductPriceBlock(product:p,compact:true),
          const SizedBox(height:6),
          _ProductRatingInline(product:p),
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
class _CustomerAddressesPageState extends State<_CustomerAddressesPage> {
  final db = Supabase.instance.client;
  bool loading = true;
  List<Map<String, dynamic>> rows = [];

  @override
  void initState() { super.initState(); load(); }

  Future<void> load() async {
    try {
      final user = db.auth.currentUser!;
      final result = await db.from('customer_addresses').select('*')
          .eq('user_id', user.id).order('is_default', ascending: false).order('created_at', ascending: false);
      if (mounted) setState(() => rows = List<Map<String, dynamic>>.from(result));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address load failed: $error')));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([Map<String, dynamic>? row]) async {
    final label = TextEditingController(text: row?['label']?.toString() ?? 'Home');
    final name = TextEditingController(text: row?['recipient_name']?.toString() ?? '');
    final phone = TextEditingController(text: row?['phone']?.toString() ?? '');
    final line1 = TextEditingController(text: row?['address_line1']?.toString() ?? '');
    final line2 = TextEditingController(text: row?['address_line2']?.toString() ?? '');
    final landmark = TextEditingController(text: row?['landmark']?.toString() ?? '');
    final city = TextEditingController(text: row?['city']?.toString() ?? '');
    final district = TextEditingController(text: row?['district']?.toString() ?? '');
    final state = TextEditingController(text: row?['state']?.toString() ?? '');
    final pincode = TextEditingController(text: row?['pincode']?.toString() ?? '');
    String countryName = (row?['country_name'] ?? 'India').toString();
    String countryCode = (row?['country_code'] ?? 'IN').toString();
    String phoneCountryCode = (row?['phone_country_code'] ?? '91').toString();
    bool isDefault = row?['is_default'] == true || rows.isEmpty;

    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final fields = <(String, TextEditingController)>[
              ('Label (Home / Work)', label), ('Full name', name),
              ('Mobile Number (Without Country Code)', phone),
              ('House / Street / Village', line1), ('Area / Address Line 2', line2),
              ('Landmark', landmark), ('City', city), ('District / Region', district),
              ('State / Province', state), ('Postal / ZIP Code', pincode),
            ];
            return AlertDialog(
              title: Text(row == null ? 'Add address' : 'Edit address'),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => showCountryPicker(
                          context: dialogContext,
                          showPhoneCode: true,
                          onSelect: (country) => setDialogState(() {
                            countryName = country.name;
                            countryCode = country.countryCode;
                            phoneCountryCode = country.phoneCode;
                          }),
                        ),
                        child: InputDecorator(
                          decoration: const InputDecoration(labelText: 'Country', border: OutlineInputBorder()),
                          child: Row(children: [
                            Expanded(child: Text(countryName)),
                            Text('+ $phoneCountryCode', style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(width: 6), const Icon(Icons.arrow_drop_down),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final field in fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: TextField(
                            controller: field.$2,
                            keyboardType: field.$1.contains('Mobile') || field.$1.contains('PIN')
                                ? TextInputType.phone : TextInputType.text,
                            decoration: InputDecoration(labelText: field.$1, border: const OutlineInputBorder()),
                          ),
                        ),
                      CheckboxListTile(
                        value: isDefault,
                        onChanged: (value) => setDialogState(() => isDefault = value ?? false),
                        title: const Text('Make default address'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                FilledButton(
                  onPressed: () {
                    final validPhone = RegExp(r'^[0-9]{6,15}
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(),
        'country_name': countryName, 'country_code': countryCode,
        'phone_country_code': phoneCountryCode, 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString() + ', ' +
                  (address['country_name'] ?? 'India').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(phone.text.trim());
                    final validPin = pincode.text.trim().isNotEmpty &&
                      (countryCode != 'IN' || RegExp(r'^[0-9]{6}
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(), 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
).hasMatch(pincode.text.trim()));
                    if (name.text.trim().isEmpty || !validPhone || line1.text.trim().isEmpty ||
                        city.text.trim().isEmpty || state.text.trim().isEmpty || !validPin || countryCode.isEmpty) {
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
            );
          },
        ),
      );

      if (saved != true || !mounted) return;
      final user = db.auth.currentUser!;
      if (isDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
      final values = <String, dynamic>{
        'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
        'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
        'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
        'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
        'state': state.text.trim(), 'pincode': pincode.text.trim(), 'is_default': isDefault,
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (row == null) {
        await db.from('customer_addresses').insert({...values, 'user_id': user.id});
      } else {
        await db.from('customer_addresses').update(values).eq('id', row['id']).eq('user_id', user.id);
      }
      await load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Address save failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pincode]) {
        controller.dispose();
      }
    }
  }

  Future<void> setDefault(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
    await db.from('customer_addresses').update({'is_default': true}).eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  Future<void> deleteAddress(Map<String, dynamic> row) async {
    final user = db.auth.currentUser!;
    await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
    await load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Addresses'), actions: [
        IconButton(onPressed: () => edit(), icon: const Icon(Icons.add_location_alt_outlined)),
      ]),
      body: loading ? const Center(child: CircularProgressIndicator()) :
        rows.isEmpty ? Center(child: FilledButton.icon(
          onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add delivery address'),
        )) : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final address in rows)
              Card(child: ListTile(
                isThreeLine: true,
                leading: Icon(address['is_default'] == true ? Icons.home : Icons.location_on_outlined),
                title: Row(children: [
                  Expanded(child: Text(address['label']?.toString() ?? 'Address')),
                  if (address['is_default'] == true) const Chip(label: Text('Default')),
                ]),
                subtitle: Text(
                  (address['recipient_name'] ?? '').toString() + ' • ' +
                  (address['phone'] ?? '').toString() + '\n' +
                  (address['address_line1'] ?? '').toString() + ', ' +
                  (address['city'] ?? '').toString() + ', ' +
                  (address['state'] ?? '').toString() + ' - ' +
                  (address['pincode'] ?? '').toString(),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') await edit(address);
                    if (value == 'default') await setDefault(address);
                    if (value == 'delete') await deleteAddress(address);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'default', child: Text('Set default')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              )),
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('Add another address')),
          ],
        ),
    );
  }
}

Future<void> _createCancellationRequest(BuildContext context,String orderId)async{
 final reason=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Request Order Cancellation'),content:TextField(controller:reason,decoration:const InputDecoration(labelText:'Cancellation Reason')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Back')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Submit Request'))]));
  if(ok!=true)return;if(reason.text.trim().isEmpty)throw Exception('Enter a cancellation reason.');
  final u=Supabase.instance.client.auth.currentUser;if(u==null)throw Exception('Sign in required.');
  await Supabase.instance.client.from('customer_order_cancellation_requests').insert({'order_id':orderId,'customer_id':u.id,'reason':reason.text.trim()});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cancellation Request Submitted For Admin Approval.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation Request Failed: $e')));}finally{reason.dispose();}
}
