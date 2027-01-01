import 'package:flutter/material.dart';
import 'workly_icon.dart';
import 'workly_spacing.dart';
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
import 'customer_levels.dart';
import 'workly_theme.dart';
import 'workly_image.dart';
import 'workly_skeleton.dart';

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
  Widget build(BuildContext context) => MaterialApp(
    title: 'Workly Mart',
    debugShowCheckedModeBanner: false,
    themeMode: ThemeMode.system,
    theme: WorklyTheme.light(),
    darkTheme: WorklyTheme.dark(),
    home: const RevosHomePage(),
  );}


class RevosHomePage extends StatefulWidget {
  const RevosHomePage({super.key});
  @override State<RevosHomePage> createState()=>_RevosHomePageState();
}
class _RevosHomePageState extends State<RevosHomePage>{
  int tab=0;String category='All',query='';bool loading=false,showHomeSkeleton=false;Timer? _homeSkeletonTimer;String? loadError;List<FarmProduct> products=[];List<Map<String,dynamic>> categoryRows=[];
  final Set<String> addingProducts={};
  @override void initState(){
    super.initState();
    _load();
  }
  Future<void> _load()async{
    if(!mounted)return;
    _homeSkeletonTimer?.cancel();
    setState(() { loading=true; showHomeSkeleton=false; loadError=null; });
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
    if(mounted){
      setState((){});
      if(products.isEmpty){
        _homeSkeletonTimer=Timer(const Duration(milliseconds:200),(){
          if(mounted&&loading&&products.isEmpty)setState(()=>showHomeSkeleton=true);
        });
      }
    }
    if(!supabaseConfigured){_homeSkeletonTimer?.cancel();if(mounted)setState(() { loading=false; showHomeSkeleton=false; loadError='The live product catalogue is not connected.'; });return;}
    try{
      final db=Supabase.instance.client;
      final rows=await db.from('products').select('id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name,district,logo_url)').eq('status','active').gt('available_quantity',0).order('created_at',ascending:false);
      final cats=await db.from('categories').select('id,name,image_url').eq('is_active',true).order('sort_order');
      final freshProducts=rows.map((r)=>FarmProduct.fromMap(r)).toList();
      final freshCategories=List<Map<String,dynamic>>.from(cats);
      await prefs.setString('workly_mart_products_v1',jsonEncode(freshProducts.map((p)=>p.toCacheMap()).toList()));
      await prefs.setString('workly_mart_categories_v1',jsonEncode(freshCategories));
      _homeSkeletonTimer?.cancel();
      if(mounted)setState(() { products=freshProducts; categoryRows=freshCategories; showHomeSkeleton=false; loadError=null; });
    }catch(_){
      // Keep the last real server snapshot; never substitute demo/fake listings.
      if(mounted)setState(()=>loadError='Could not refresh the catalogue. Showing saved products when available.');
    }finally{_homeSkeletonTimer?.cancel();if(mounted)setState(() { loading=false; showHomeSkeleton=false; });}
  }
  Future<void> _auth()async{
    if(!supabaseConfigured){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Supabase is not configured.')));return;}
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,builder:(_)=>const _AuthSheet());
    if(mounted)setState((){});
  }
  Future<void> _add(FarmProduct p)async{
    if(!supabaseConfigured||p.id==null){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Sign in to add live products to cart.')));return;}
    final db=Supabase.instance.client;if(db.auth.currentUser==null){await _auth();return;}
    final productId=p.id!;
    if(addingProducts.contains(productId))return;
    setState(()=>addingProducts.add(productId));
    try{
      final existing=await db.from('cart_items').select('id,quantity').eq('user_id',db.auth.currentUser!.id).eq('product_id',p.id!).maybeSingle();
      if(existing==null){
        await db.from('cart_items').insert({'user_id':db.auth.currentUser!.id,'product_id':p.id,'quantity':1});
      }else{
        await db.from('cart_items').update({'quantity':((existing['quantity'] as num?)??0).toInt()+1}).eq('id',existing['id']);
      }
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Cart quantity updated')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cart update failed: $e')));}
    finally{if(mounted)setState(()=>addingProducts.remove(productId));}
  }
  @override Widget build(BuildContext context){
    final list=products.where((p)=>(category=='All'||p.category==category)&&p.name.toLowerCase().contains(query.toLowerCase())).toList();
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      body:SafeArea(child:IndexedStack(index:tab,children:[_home(list),_categories(),_OrdersPage(),_AccountPage(onSignIn:_auth,onOrdersTap:()=>setState(()=>tab=2))])),
      bottomNavigationBar:NavigationBar(labelBehavior:NavigationDestinationLabelBehavior.alwaysShow,backgroundColor:Theme.of(context).colorScheme.surface,selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const[
        NavigationDestination(icon:WorklyIcon(Icons.storefront_outlined),selectedIcon:WorklyIcon(Icons.storefront,selected:true),label:'Home'),
        NavigationDestination(icon:WorklyIcon(Icons.grid_view_outlined),selectedIcon:WorklyIcon(Icons.grid_view_rounded,selected:true),label:'Categories'),
        NavigationDestination(icon:WorklyIcon(Icons.receipt_long_outlined),selectedIcon:WorklyIcon(Icons.receipt_long,selected:true),label:'Orders'),
        NavigationDestination(icon:WorklyIcon(Icons.menu),selectedIcon:WorklyIcon(Icons.menu_open,selected:true),label:'More')]));
  }
  Widget _home(List<FarmProduct> list)=>RefreshIndicator(onRefresh:_load,child:CustomScrollView(slivers:[
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,8,18,14),child:Row(children:[
      SizedBox(
        width:58,height:58,
        child:Image.network(
          'https://bwbzcohfordgshszwggg.supabase.co/storage/v1/object/public/Workly%20Mart/file_00000000ec1092118e98f969c668e53f.png',
          fit:BoxFit.contain,
          errorBuilder:(_,__,___)=>const Icon(Icons.shopping_bag_outlined,color:Color(0xFF176B3A),size:38),
        ),
      ),
      const SizedBox(width:10),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        Text('Workly Mart',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
          style:TextStyle(color:Theme.of(context).colorScheme.onSurface,fontSize:20,fontWeight:FontWeight.w900,letterSpacing:-.3)),
        Text('Shop Everything',maxLines:1,overflow:TextOverflow.ellipsis,
          style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:11,fontWeight:FontWeight.w500)),
      ])),
      IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SavedProductsPage())),icon:const Icon(Icons.favorite_border),tooltip:'Wishlist'),
      IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CartPage())),icon:const Icon(Icons.shopping_bag_outlined)),
      ]))),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:InkWell(
      borderRadius:BorderRadius.circular(WorklyRadius.card),
      onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>SearchProductsPage(products:products,onAdd:_add))),
      child:Container(height:54,padding:const EdgeInsets.symmetric(horizontal:16),decoration:BoxDecoration(
        color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(WorklyRadius.card),
        boxShadow:[BoxShadow(color:Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? .10 : .035),blurRadius:10,offset:const Offset(0,3))],
        border:Border.all(color:Theme.of(context).dividerColor)),
        child:Row(children:[Icon(Icons.search,color:Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width:10),Expanded(child:Text('Search products, brands and categories',maxLines:1,softWrap:false,overflow:TextOverflow.ellipsis,
            style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:14))),]))))),
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 4),
        child: Container(
          padding: const EdgeInsets.all(WorklySpace.x5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            boxShadow: [BoxShadow(color: const Color(0xFF176B3A).withOpacity(.20), blurRadius: 22, offset: const Offset(0, 10))],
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
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0x33FFFFFF),
                      borderRadius: BorderRadius.circular(WorklyRadius.featured),
                    ),
                    child: const Text(
                      'YOUR EVERYDAY MARKETPLACE',
                      style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Everything you need,\nall in one place.',
                    style: TextStyle(color: Colors.white, fontSize: 23, height: 1.08, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Discover great products at prices you love',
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
        Container(width:58,height:58,alignment:Alignment.center,decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(WorklyRadius.card),border:Border.all(color:category==cat?const Color(0xFF176B3A):Theme.of(context).dividerColor)),child:logo.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(WorklyRadius.card),child:Image.network(logo,width:58,height:58,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Text(_emojiFor(cat),style:const TextStyle(fontSize:27)))):Text(_emojiFor(cat),style:const TextStyle(fontSize:27))),
        const SizedBox(height:6),Text(cat,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),maxLines:1,overflow:TextOverflow.ellipsis)])));
    }))),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,20,18,12),child:Row(children:[const Expanded(child:Text('Popular products',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900))),if(loading)const SizedBox(width:WorklySpace.x4,height:16,child:CircularProgressIndicator(strokeWidth:2)),Text(list.length.toString()+' items',style:const TextStyle(color:Color(0xFF788178),fontSize:11))]))),
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      sliver: SliverGrid(
        delegate: SliverChildBuilderDelegate((ctx, i) {
          final isSkeleton=showHomeSkeleton&&list.isEmpty;
          if(isSkeleton)return AnimatedSwitcher(
            duration:const Duration(milliseconds:200),
            child:KeyedSubtree(key:ValueKey('home-skeleton-$i'),child:WorklyProductSkeleton(index:i)),
          );
          final p = list[i];
          return AnimatedSwitcher(
            duration:const Duration(milliseconds:200),
            child:KeyedSubtree(
              key:ValueKey('home-product-${p.id??p.name}'),
              child:InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => ProductDetailsPage(product: p, onAdd: () => _add(p)),
            )),
            borderRadius: BorderRadius.circular(WorklyRadius.card),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(WorklyRadius.featured),
                border: Border.all(color: Theme.of(context).dividerColor.withOpacity(.72)),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? .12 : .045), blurRadius: 18, offset: const Offset(0, 7))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Stack(children: [
                    Positioned.fill(child: Container(
                      width: double.infinity,
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: p.imageUrl == null
                        ? const _ProductImageFallback(compact:true)
                        : WorklyNetworkImage(url:p.imageUrl!,aspectRatio:WorklyImageRatio.thumbnail,semanticLabel:'${p.name} product photo'),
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
                        (p.sellerLogoUrl?.isNotEmpty??false)?WorklyNetworkAvatar(url:p.sellerLogoUrl!,radius:10,semanticLabel:'${p.sellerName??'Seller'} store logo',fallbackIcon:Icons.storefront):CircleAvatar(radius:10,backgroundColor:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.storefront,size:12)),
                        const SizedBox(width: 5),
                        Expanded(child: Text(p.sellerName ?? 'Seller', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant))),
                      ]),
                    ],
                    const SizedBox(height: 4),
                    _ProductPriceBlock(product:p,compact:true),
                    const SizedBox(height: 6),
                    _ProductCartButton(product:p),
                  ]),
                ),
              ]),
            ),
          )),
        );
        }, childCount: showHomeSkeleton&&list.isEmpty?6:list.length),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: .62,
        ),
      ),
    ),
    SliverToBoxAdapter(child:list.isEmpty&&!showHomeSkeleton?Padding(padding:const EdgeInsets.all(30),child:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(loadError!=null?Icons.cloud_off_outlined:Icons.inventory_2_outlined,size:38,color:Theme.of(context).colorScheme.onSurfaceVariant),const SizedBox(height:10),Text(loadError!=null?'Catalogue unavailable':query.trim().isNotEmpty?'No products match your search':'No products available right now',style:const TextStyle(fontWeight:FontWeight.w800)),if(loadError!=null)Padding(padding:const EdgeInsets.only(top:6),child:Text(loadError!,textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall)),if(loadError!=null)TextButton.icon(onPressed:loading?null:_load,icon:const Icon(Icons.refresh),label:const Text('Try again'))]))):const SizedBox.shrink()),
  ]));
  @override void dispose(){_homeSkeletonTimer?.cancel();super.dispose();}
  Widget _categories()=>Scaffold(
    backgroundColor:Theme.of(context).scaffoldBackgroundColor,
    appBar:AppBar(title:const Text('Categories',style:TextStyle(fontWeight:FontWeight.w900))),
    body:categoryRows.isEmpty
      ?const Center(child:Text('No categories available yet'))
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
            borderRadius:BorderRadius.circular(WorklyRadius.featured),
            clipBehavior:Clip.antiAlias,
            child:InkWell(
              onTap:()=>Navigator.push(context,MaterialPageRoute<void>(
                builder:(_)=>CategoryProductsPage(
                  category:c,
                  products:products.where((p)=>p.category.toLowerCase()==c.toLowerCase()).toList(),
                  onAdd:_add,
                ),
              )),
              child:Container(
                decoration:BoxDecoration(
                  borderRadius:BorderRadius.circular(WorklyRadius.featured),
                  border:Border.all(color:colors.outlineVariant.withOpacity(.58)),
                  boxShadow:[BoxShadow(color:Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? .10 : .035),blurRadius:10,offset:const Offset(0,3))],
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
                          ? WorklyNetworkImage(url:categoryRows[index]['image_url'].toString(),aspectRatio:WorklyImageRatio.thumbnail,semanticLabel:'$c category image',radius:WorklyRadius.image,placeholderIcon:Icons.category_outlined)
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
      .select('products(id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles(store_name,district,logo_url))')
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
        body:const _EmptyPage(icon:Icons.favorite_border,title:'Sign in to view your wishlist',subtitle:'Your Saved Products Will Appear Here.'));
    }
    return Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      appBar:AppBar(title:const Text('Wishlist',style:TextStyle(fontWeight:FontWeight.w900)),
        actions:[IconButton(onPressed:()=>setState(()=>saved=_load()),icon:const Icon(Icons.refresh))]),
      body:FutureBuilder<List<FarmProduct>>(future:saved,builder:(context,snapshot){
        if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
        if(snapshot.hasError)return Center(child:Text('Wishlist Unavailable: '+snapshot.error.toString()));
        final products=snapshot.data??[];
        if(products.isEmpty)return const _EmptyPage(icon:Icons.favorite_border,title:'Your wishlist is empty',subtitle:'Save products to find them here.');
        return GridView.builder(padding:const EdgeInsets.fromLTRB(16,14,16,24),itemCount:products.length,
          gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:12,mainAxisSpacing:12,childAspectRatio:.62),
          itemBuilder:(context,index){
            final p=products[index];
            return Stack(children:[
              Positioned.fill(child:_MarketplaceProductCard(product:p,
                onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>ProductDetailsPage(product:p,onAdd:()=>_add(p)))))),
              Positioned(right:3,top:3,child:_ProductFavoriteButton(product:p,onChanged:(){
                if(mounted)setState(()=>saved=_load());
              })),
            ]);
          });
      }));
  }
}

class ProductMediaGallery extends StatefulWidget {
  const ProductMediaGallery({super.key,required this.images,required this.videoUrl});
  final List<String> images; final String? videoUrl;
  @override State<ProductMediaGallery> createState()=>_ProductMediaGalleryState();
}
class _ProductMediaGalleryState extends State<ProductMediaGallery>{
  final PageController controller=PageController(); int page=0;
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final total=widget.images.length+(widget.videoUrl?.isNotEmpty==true?1:0);
    if(total==0)return const _ProductImageFallback();
    return Stack(fit:StackFit.expand,children:[
      PageView.builder(controller:controller,itemCount:total,onPageChanged:(v)=>setState(()=>page=v),itemBuilder:(context,index){
        if(index<widget.images.length)return WorklyNetworkImage(url:widget.images[index],aspectRatio:WorklyImageRatio.thumbnail,fit:BoxFit.contain,semanticLabel:'Product photo ${index+1} of ${widget.images.length}',radius:0);
        return _ProductVideoPlayer(url:widget.videoUrl!);
      }),
      if(total>1)Positioned(bottom:12,left:0,right:0,child:Row(mainAxisAlignment:MainAxisAlignment.center,children:List.generate(total,(i)=>Container(width:7,height:7,margin:const EdgeInsets.symmetric(horizontal:3),decoration:BoxDecoration(shape:BoxShape.circle,color:i==page?Colors.white:Colors.white54))))),
      if(total>1)Positioned(top:12,right:12,child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:5),decoration:BoxDecoration(color:Colors.black54,borderRadius:BorderRadius.circular(WorklyRadius.featured)),child:Text('${page+1}/$total',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700))))
    ]);
  }
}
class _ProductImageFallback extends StatelessWidget{
 const _ProductImageFallback({this.compact=false});final bool compact;
 @override Widget build(BuildContext context)=>Container(width:double.infinity,height:double.infinity,color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,padding:EdgeInsets.all(compact?8:20),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.image_not_supported_outlined,size:compact?28:48,color:Theme.of(context).colorScheme.onSurfaceVariant),if(!compact)...[const SizedBox(height:8),Text('Product image unavailable',textAlign:TextAlign.center,style:Theme.of(context).textTheme.bodySmall)]]));
}
class _ProductVideoPlayer extends StatefulWidget{const _ProductVideoPlayer({required this.url});final String url;@override State<_ProductVideoPlayer> createState()=>_ProductVideoPlayerState();}
class _ProductVideoPlayerState extends State<_ProductVideoPlayer>{
 late final VideoPlayerController player=VideoPlayerController.networkUrl(Uri.parse(widget.url));
 bool failed=false;
 @override void initState(){super.initState();_initialize();}
 Future<void> _initialize() async {
  try {
   await player.initialize();
   if(mounted)setState((){});
  } catch (_) {
   if(mounted)setState(()=>failed=true);
  }
 }
 @override void dispose(){player.dispose();super.dispose();}
 @override Widget build(BuildContext context)=>Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:failed?const _ProductImageFallback():player.value.isInitialized?Stack(alignment:Alignment.center,children:[AspectRatio(aspectRatio:player.value.aspectRatio,child:VideoPlayer(player)),IconButton(onPressed:(){setState(()=>player.value.isPlaying?player.pause():player.play());},icon:Icon(player.value.isPlaying?Icons.pause_circle:Icons.play_circle,color:Colors.white,size:58))]):const Center(child:CircularProgressIndicator()));
}

class ProductDetailsPage extends StatefulWidget {
  const ProductDetailsPage({super.key,required this.product,required this.onAdd});
  final FarmProduct product;
  final Future<void> Function() onAdd;
  @override State<ProductDetailsPage> createState()=>_ProductDetailsPageState();
}
class _ProductDetailsPageState extends State<ProductDetailsPage>{
  bool favorite=false,loading=true,saving=false,favoriteSaving=false,canReview=false;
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
    if(favoriteSaving)return;
    final next=!favorite;setState(() { favorite=next; favoriteSaving=true; });
    try{
      final q=Supabase.instance.client.from('product_favorites');
      if(next){await q.insert({'user_id':user.id,'product_id':widget.product.id});}
      else{await q.delete().eq('user_id',user.id).eq('product_id',widget.product.id!);}
    }catch(e){if(mounted){setState(()=>favorite=!next);ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Could not update favourites: $e')));}}
    finally{if(mounted)setState(()=>favoriteSaving=false);}
  }
  Future<void> _submitReview()async{
    if(saving)return;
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
      IconButton(tooltip:favoriteSaving?'Updating wishlist':'Wishlist',onPressed:favoriteSaving?null:_toggleFavorite,icon:favoriteSaving?const SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2)):Icon(favorite?Icons.favorite:Icons.favorite_border,color:favorite?Colors.red:null))
    ]),body:ListView(padding:const EdgeInsets.only(bottom:18),children:[
      AspectRatio(aspectRatio:WorklyImageRatio.thumbnail,child:ProductMediaGallery(images:p.imageUrls.isNotEmpty?p.imageUrls:(p.imageUrl==null?const <String>[]:[p.imageUrl!]),videoUrl:p.videoUrl)),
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
          (p.sellerLogoUrl?.isNotEmpty??false)?WorklyNetworkAvatar(url:p.sellerLogoUrl!,radius:17,semanticLabel:'${p.sellerName??'Seller'} store logo',fallbackIcon:Icons.storefront):CircleAvatar(radius:17,backgroundColor:Theme.of(context).colorScheme.surfaceContainerHighest,child:const Icon(Icons.storefront,size:18)),
          const SizedBox(width:9),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(p.sellerName??'Verified seller',style:const TextStyle(fontWeight:FontWeight.w800)),
            if(p.sellerDistrict!=null)Text(p.sellerDistrict!,style:Theme.of(context).textTheme.bodySmall),
          ])),
        ])),
        if(productOrders.isNotEmpty)...[
          const Divider(height:30),
          const Text('Order tracking',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
          const SizedBox(height:10),
          ...productOrders.map((order){
            final assignments=order['delivery_assignments'] is List?order['delivery_assignments'] as List:<dynamic>[];
            final assignment=assignments.isNotEmpty&&assignments.first is Map?assignments.first as Map:null;
            final partner=assignment?['delivery_partner_profiles'] is Map?assignment!['delivery_partner_profiles'] as Map:<String,dynamic>{};
            final deliveryStatus=(assignment?['status']??order['status']??'order placed').toString().replaceAll('_',' ');
            return Card(child:Padding(padding:const EdgeInsets.all(WorklySpace.x3),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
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
                  if(points.isEmpty)return const Padding(padding:EdgeInsets.only(top:6),child:Text('Live location appears when your delivery partner shares GPS.'));
                  final point=points.first;
                  final lat=(point['latitude'] as num).toDouble(),lng=(point['longitude'] as num).toDouble();
                  return Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[
                    Text('Live GPS: ${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'),
                    TextButton(onPressed:()=>launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'),mode:LaunchMode.externalApplication),child:const Text('Open map')),
                  ]);
                },
              ),
              if(assignment==null)const Text('Waiting for a delivery partner.'),
              if(assignment?['proof_note']!=null&&assignment!['proof_note'].toString().isNotEmpty)
                Text('Delivery update: ${assignment['proof_note']}'),
            ])));
          }),
        ],
        const Divider(height:32),Row(children:[const Expanded(child:Text('Customer reviews',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900))),Text(reviews.length.toString()+' reviews',style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant))]),
        if(loading)const Padding(padding:EdgeInsets.all(WorklySpace.x4),child:Center(child:CircularProgressIndicator())),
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
            TextField(controller:reviewText,maxLines:3,decoration:const InputDecoration(hintText:'Write a product review',border:OutlineInputBorder())),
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
          style:OutlinedButton.styleFrom(minimumSize:const Size(0,54),side:BorderSide(color:Theme.of(context).colorScheme.primary,width:1.4),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(WorklyRadius.card))),
        )),
        const SizedBox(width:10),
        Expanded(child:FilledButton(
          onPressed:()async{await widget.onAdd();if(mounted)Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CartPage()));},
          style:FilledButton.styleFrom(backgroundColor:const Color(0xFFFFD600),foregroundColor:const Color(0xFF202020),minimumSize:const Size(0,54),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(WorklyRadius.card))),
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
        final found=rows.map((r)=>FarmProduct.fromMap(r)).toList();
        final names=<String>{};
        for(final p in found){if(p.name.toLowerCase().contains(term.toLowerCase()))names.add(p.name);}
        if(mounted&&term==query)setState((){results=found;suggestions=names.take(8).toList();});      }else{
        final found=widget.products.where((p)=>p.name.toLowerCase().contains(term.toLowerCase())||
          p.category.toLowerCase().contains(term.toLowerCase())||(p.description??'').toLowerCase().contains(term.toLowerCase())).toList();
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
          hintText:'Search products, brands and categories',
          prefixIcon:const Icon(Icons.search),
          suffixIcon:Row(mainAxisSize:MainAxisSize.min,children:[
            IconButton(tooltip:'Wishlist',onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SavedProductsPage())),icon:const Icon(Icons.favorite_border)),
            IconButton(tooltip:'Cart',onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const _CartPage())),icon:const Icon(Icons.shopping_bag_outlined)),
          ]),
          filled:true,fillColor:colors.surface,
          contentPadding:const EdgeInsets.symmetric(vertical:13),
          border:OutlineInputBorder(borderRadius:BorderRadius.circular(WorklyRadius.card),borderSide:BorderSide(color:colors.outlineVariant)),
          enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(WorklyRadius.card),borderSide:BorderSide(color:colors.outlineVariant)),
        ),
      )),
      if(showSuggestions)...[
        SizedBox(
          height:(MediaQuery.sizeOf(context).height*.35).clamp(80.0,240.0).toDouble(),
          child:ListView.builder(
            shrinkWrap:true,
            keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount:suggestions.length,
            itemBuilder:(context,index){
              final suggestion=suggestions[index];
              return ListTile(dense:true,leading:const Icon(Icons.search),
                title:Text(suggestion,maxLines:1,overflow:TextOverflow.ellipsis),
                trailing:const Icon(Icons.north_west,size:17),onTap:()=>_choose(suggestion));
            },
          ),
        ),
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
    if(loading)return const SizedBox(height:WorklySpace.x8,child:Center(child:SizedBox(width:14,height:14,child:CircularProgressIndicator(strokeWidth:2))));
    if(quantity==0)return SizedBox(width:double.infinity,height:32,child:OutlinedButton(
      onPressed:busy?null:()=>_change(1),
      style:OutlinedButton.styleFrom(foregroundColor:const Color(0xFF176B3A),side:const BorderSide(color:Color(0xFFB7D3B8)),padding:EdgeInsets.zero),
      child:Text(busy?'Adding...':'Add To Cart',style:const TextStyle(fontSize:10,fontWeight:FontWeight.w800))));
    return SizedBox(height:WorklySpace.x8,child:Row(children:[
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
      onTap:onTap,borderRadius:BorderRadius.circular(WorklyRadius.card),
      child:Container(clipBehavior:Clip.antiAlias,
        decoration:BoxDecoration(color:colors.surface,borderRadius:BorderRadius.circular(WorklyRadius.featured),
          border:Border.all(color:colors.outlineVariant.withOpacity(.65)),
          boxShadow:[BoxShadow(color:Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? .12 : .045),blurRadius:18,offset:const Offset(0,7))]),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Stack(children:[
            Positioned.fill(child:Container(width:double.infinity,color:colors.surfaceContainerHighest,
              alignment:Alignment.center,
              child:product.imageUrl==null?const _ProductImageFallback(compact:true):
                WorklyNetworkImage(url:product.imageUrl!,aspectRatio:WorklyImageRatio.thumbnail,semanticLabel:'${product.name} product photo',radius:0))),
            Positioned(top:3,right:3,child:_ProductFavoriteButton(product:product)),
          ])),
          Padding(padding:const EdgeInsets.fromLTRB(10,9,10,10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(product.name,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),
            if(product.sellerName!=null||product.sellerLogoUrl!=null)...[
              const SizedBox(height:5),
              Row(children:[
                (product.sellerLogoUrl?.isNotEmpty??false)?WorklyNetworkAvatar(url:product.sellerLogoUrl!,radius:10,semanticLabel:'${product.sellerName??'Seller'} store logo',fallbackIcon:Icons.storefront):CircleAvatar(radius:10,backgroundColor:colors.surfaceContainerHighest,child:const Icon(Icons.storefront,size:12)),
                const SizedBox(width:5),
                Expanded(child:Text(product.sellerName??'Seller',maxLines:1,overflow:TextOverflow.ellipsis,
                  style:TextStyle(fontSize:10,color:colors.onSurfaceVariant))),
              ]),
            ],
            const SizedBox(height:4),
            _ProductPriceBlock(product:product,compact:true),
            const SizedBox(height:6),
            _ProductCartButton(product:product),
          ])),
        ]),
      ),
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
    this.imageUrls = const <String>[],
    this.videoUrl,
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

  Map<String,dynamic> toCacheMap()=>{'id':id,'seller_id':sellerId,'discount_percent':discountPercent,'image_paths':imageUrls.isNotEmpty?imageUrls:(imageUrl==null?[]:[imageUrl]),'video_url':videoUrl,'name':name,'price':price,'unit':unit,'description':description,'available_quantity':availableQuantity,'categories':{'name':category},'seller_profiles':{'store_name':sellerName,'district':sellerDistrict,'logo_url':sellerLogoUrl}};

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