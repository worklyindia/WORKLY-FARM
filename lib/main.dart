import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'workly_motion.dart';
import 'hold_to_confirm_button.dart';
import 'package:flutter/services.dart';
import 'shiprocket_customer_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show FontFeature;
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'seller_portal.dart';
import 'seller_levels.dart';
import 'customer_levels.dart';
import 'legal_pages.dart';
import 'support_page.dart';
import 'faq_page.dart';
import 'seller_invoice.dart';
import 'admin_shared_cost_settings.dart';
import 'admin_product_management_page.dart';
import 'single_flight_action.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
bool get supabaseConfigured => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

// Tracks the live drag extent of the cart sheet so the page beneath follows the finger.
final ValueNotifier<double> _cartSheetProgress = ValueNotifier<double>(0);

String _newCheckoutIdempotencyKey() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20, 32)}';
}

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
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.light),
          scaffoldBackgroundColor: const Color(0xFFF6F8F5),
          appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF6F8F5), elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
          inputDecorationTheme: InputDecorationTheme(
            filled: true, fillColor: const Color(0xFFF1F4F0),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE3E9E2))),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: green, width: 1.5)),
          ),
          filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: const TextStyle(fontWeight: FontWeight.w800))),
          outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
          navigationBarTheme: NavigationBarThemeData(height: 80, elevation: 0, indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
          snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        ),
        darkTheme: ThemeData(
          useMaterial3: true, brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.dark),
          scaffoldBackgroundColor: const Color(0xFF101512),
          appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF101512), elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
          cardColor: const Color(0xFF1B241E),
          inputDecorationTheme: InputDecorationTheme(
            filled: true, fillColor: const Color(0xFF1B241E),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF2A382F))),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF79C98D), width: 1.5)),
          ),
          filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), textStyle: const TextStyle(fontWeight: FontWeight.w800))),
          outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
          navigationBarTheme: NavigationBarThemeData(height: 80, elevation: 0, indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))),
          snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        ),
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
     child:_AnimatedNumberText(value:count>99?'99+':count.toString(),style:const TextStyle(color:Colors.white,fontSize:9,fontWeight:FontWeight.w800,fontFeatures:[FontFeature.tabularFigures()])),
    )),
   ]),
  ),
 );
}

Future<String> _getCustomerCountryCode() async {
  final db = Supabase.instance.client;
  final user = db.auth.currentUser;
  if (user == null) return 'IN';
  try {
    final address = await db.from('customer_addresses')
        .select('country_code')
        .eq('user_id', user.id)
        .order('is_default', ascending: false)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    final code = address?['country_code']?.toString().trim().toUpperCase();
    if (code != null && code.length == 2 && RegExp(r'^[A-Z]{2}').hasMatch(code)) return code;
  } catch (_) {}
  return 'IN';
}

class RevosHomePage extends StatefulWidget {
  const RevosHomePage({super.key});
  @override State<RevosHomePage> createState()=>_RevosHomePageState();
}
class _RevosHomePageState extends State<RevosHomePage> with SingleTickerProviderStateMixin{
  int tab=0;double _tabDirection=1;String category='All',query='';bool loading=false;bool _showHomeSkeleton=false;bool _animateHomeHandoff=false;Timer? _homeSkeletonTimer;Timer? _homeHandoffTimer;List<FarmProduct> products=[];List<Map<String,dynamic>> categoryRows=[];
  late final AnimationController _tabPillController;
  @override void initState(){
    super.initState();
    _tabPillController=AnimationController.unbounded(vsync:this)..value=0;
    _load();
  }
  @override
  void dispose(){
    _homeSkeletonTimer?.cancel();
    _homeHandoffTimer?.cancel();
    _tabPillController.dispose();
    super.dispose();
  }
  void _selectTab(int value){
    if(value==tab)return;
    setState((){_tabDirection=value>tab?1.0:-1.0;tab=value;});
    _tabPillController.stop();
    if(MediaQuery.of(context).disableAnimations){
      _tabPillController.value=value.toDouble();
    }else{
      _tabPillController.animateWith(
        SpringSimulation(WorklyMotion.fingerSpring,_tabPillController.value,value.toDouble(),0),
      );
    }
  }
  Widget _bottomNavigationBar(){
    const labels=['Home','Categories','Orders','More'];
    const icons=[Icons.storefront_outlined,Icons.grid_view_rounded,Icons.receipt_long_outlined,Icons.menu];
    const selectedIcons=[Icons.storefront,Icons.grid_view_rounded,Icons.receipt_long,Icons.menu];
    return SafeArea(
      top:false,
      child:Container(
        height:80,
        decoration:BoxDecoration(
          color:Theme.of(context).colorScheme.surface,
          border:Border(top:BorderSide(color:Theme.of(context).dividerColor.withValues(alpha:.65))),
        ),
        child:LayoutBuilder(builder:(context,constraints){
          final cellWidth=constraints.maxWidth/labels.length;
          return Stack(children:[
            AnimatedBuilder(
              animation:_tabPillController,
              builder:(context,_)=>Positioned(
                left:_tabPillController.value.clamp(0.0,3.0).toDouble()*cellWidth,
                top:7,width:cellWidth,height:42,
                child:Center(child:Container(
                  width:58,height:34,
                  decoration:BoxDecoration(
                    color:Theme.of(context).colorScheme.primaryContainer,
                    borderRadius:BorderRadius.circular(18),
                  ),
                )),
              ),
            ),
            Row(children:List.generate(labels.length,(index)=>Expanded(
              child:Semantics(
                button:true,selected:tab==index,label:labels[index],
                child:WorklyPressable(
                  child:InkWell(
                    onTap:()=>_selectTab(index),
                    child:SizedBox(height:80,child:Column(
                    mainAxisAlignment:MainAxisAlignment.center,
                    children:[
                      Icon(tab==index?selectedIcons[index]:icons[index],size:23,
                        color:tab==index?Theme.of(context).colorScheme.onSurface:Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(height:5),
                      Text(labels[index],style:TextStyle(
                        fontSize:11,fontWeight:tab==index?FontWeight.w800:FontWeight.w600,
                        color:tab==index?Theme.of(context).colorScheme.onSurface:Theme.of(context).colorScheme.onSurfaceVariant,
                      )),
                    ],
                  )),
                  ),
                ),
              ),
            ))),
          ]);
        }),
      ),
    );
  }
  void _cancelHomeSkeleton(){
    _homeSkeletonTimer?.cancel();
    if(_showHomeSkeleton){
      _homeHandoffTimer?.cancel();
      _homeHandoffTimer=Timer(const Duration(milliseconds: 700),(){
        if(mounted)setState(()=>_animateHomeHandoff=false);
      });
      _animateHomeHandoff=true;
      _showHomeSkeleton=false;
    }
  }
  Future<void> _load()async{
    if(!mounted)return;
    _homeSkeletonTimer?.cancel();
    _homeHandoffTimer?.cancel();
    setState((){loading=true;_showHomeSkeleton=false;_animateHomeHandoff=false;});
    _homeSkeletonTimer=Timer(const Duration(milliseconds: 200),(){
      if(mounted&&loading&&products.isEmpty){
        setState(()=>_showHomeSkeleton=true);
      }
    });
    final prefs=await SharedPreferences.getInstance();
    final countryCode=await _getCustomerCountryCode();
    // Keep offline catalogue snapshots isolated by the customer's delivery country.
    final productCacheKey='workly_products_country_$countryCode';
    final cachedProducts=prefs.getString(productCacheKey);
    final cachedCategories=prefs.getString('workly_mart_categories_v1');
    if(cachedProducts!=null){
      try{final decoded=jsonDecode(cachedProducts) as List;products=decoded.map((e)=>FarmProduct.fromMap(Map<String,dynamic>.from(e))).toList();}catch(_){ }
    }
    if(cachedCategories!=null){
      try{categoryRows=List<Map<String,dynamic>>.from((jsonDecode(cachedCategories) as List).map((e)=>Map<String,dynamic>.from(e)));}catch(_){ }
    }
    if(products.isNotEmpty)_cancelHomeSkeleton();
    if(mounted)setState((){});
    if(!supabaseConfigured){_homeSkeletonTimer?.cancel();if(mounted)setState(()=>loading=false);return;}
    try{
      final db=Supabase.instance.client;
      final rows=await db.from('products').select('id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles:seller_profiles_public!inner(pickup_country_code,store_name,district,logo_url),product_reviews(rating)').eq('status','active').gt('available_quantity',0).eq('seller_profiles.pickup_country_code',countryCode).order('created_at',ascending:false);
      final cats=await db.from('categories').select('id,name,image_url').eq('is_active',true).order('sort_order');
      final freshProducts=rows.map((r)=>FarmProduct.fromMap(r)).toList()..sort(_compareProductRatings);
      final freshCategories=List<Map<String,dynamic>>.from(cats);
      await prefs.setString(productCacheKey,jsonEncode(freshProducts.map((p)=>p.toCacheMap()).toList()));
      await prefs.setString('workly_mart_categories_v1',jsonEncode(freshCategories));
      if(freshProducts.isNotEmpty)_cancelHomeSkeleton();
      if(mounted)setState(()=>products=freshProducts);
      if(mounted)setState(()=>categoryRows=freshCategories);
    }catch(_){
      // Keep the last real cached catalogue; never substitute demo/fake listings.
      if(mounted&&products.isEmpty)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No Saved Products Available Offline. Connect To The Internet To Refresh.')));
    }finally{
      _homeSkeletonTimer?.cancel();
      if(mounted)setState((){loading=false;_showHomeSkeleton=false;});
    }
  }
  Future<void> _auth()async{
    if(!supabaseConfigured){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Supabase is not configured.')));return;}
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,barrierColor:Colors.transparent,builder:(_)=>const _AuthSheet());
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

    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cart update failed: $e')));}
  }
  @override Widget build(BuildContext context){
    final list=products.where((p)=>(category=='All'||p.category==category)&&p.name.toLowerCase().contains(query.toLowerCase())).toList()..sort(_compareProductRatings);
    final reduceMotion=MediaQuery.of(context).disableAnimations;
    return _recedeUnderSheet(context,Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,
      body:SafeArea(child:AnimatedSwitcher(
        duration:Duration(milliseconds:reduceMotion?100:300),
        reverseDuration:Duration(milliseconds:reduceMotion?100:300),
        switchInCurve:Curves.easeOutCubic,
        switchOutCurve:Curves.easeInCubic,
        transitionBuilder:(child,animation)=>reduceMotion
          ? FadeTransition(opacity:animation,child:child)
          : SlideTransition(
              position:Tween<Offset>(begin:Offset(_tabDirection,0),end:Offset.zero).animate(animation),
              child:FadeTransition(opacity:animation,child:child),
            ),
        child:KeyedSubtree(
          key:ValueKey<int>(tab),
          child:tab==0 ? _home(list) : tab==1 ? _categories() : tab==2 ? const _OrdersPage() : _AccountPage(onSignIn:_auth,onOrdersTap:()=>_selectTab(2)),
        ),
      )),
      bottomNavigationBar:_bottomNavigationBar()));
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
          style:TextStyle(color:Theme.of(context).colorScheme.onSurface,fontSize:19,fontWeight:FontWeight.w800,letterSpacing:.1)),
        Text('Everything Store',maxLines:1,overflow:TextOverflow.ellipsis,
          style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontSize:11,fontWeight:FontWeight.w500)),
      ])),
      const _WishlistHeaderButton(),
      IconButton(onPressed:()=>_openCartSheet(context),icon:const Icon(Icons.shopping_bag_outlined)),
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
          constraints: const BoxConstraints(minHeight: 170),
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
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(height: 18),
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
      const Expanded(child:Text('Shop By Category',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900))),
      TextButton(onPressed:()=>_selectTab(1),child:const Text('View all'))
    ]))),
    SliverToBoxAdapter(child:_showHomeSkeleton&&categoryRows.isEmpty
      ? const _HomeCategorySkeletonStrip()
      : SizedBox(height:92,child:ListView.separated(padding:const EdgeInsets.symmetric(horizontal:18),scrollDirection:Axis.horizontal,itemCount:categoryRows.length,separatorBuilder:(_,__)=>const SizedBox(width:12),itemBuilder:(ctx,i){
      final row=categoryRows[i];final cat=row['name'].toString();final logo=row['image_url']?.toString()??'';
      return GestureDetector(onTap:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>CategoryProductsPage(category:cat,products:(products.where((p)=>p.category.toLowerCase()==cat.toLowerCase()).toList()..sort(_compareProductRatings)),onAdd:_add))),child:SizedBox(width:68,child:Column(children:[
        Container(width:58,height:58,alignment:Alignment.center,decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(18),border:Border.all(color:category==cat?const Color(0xFF176B3A):Theme.of(context).dividerColor)),child:logo.isNotEmpty?ClipRRect(borderRadius:BorderRadius.circular(16),child:Image.network(logo,width:58,height:58,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(_categoryIcon(cat),size:27))):Icon(_categoryIcon(cat),size:27)),
        const SizedBox(height:6),Text(cat,style:const TextStyle(fontSize:10,fontWeight:FontWeight.w700),maxLines:1,overflow:TextOverflow.ellipsis)])));
    }))),
    SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.fromLTRB(18,20,18,12),child:Row(children:[const Expanded(child:Text('Popular Products',style:TextStyle(fontSize:17,fontWeight:FontWeight.w900))),if(_showHomeSkeleton&&list.isEmpty)const _HomeSkeletonBar(width:42,height:12) else Text(list.length.toString()+' items',style:const TextStyle(color:Color(0xFF788178),fontSize:11))]))),
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      sliver: SliverGrid(
        delegate: SliverChildBuilderDelegate((ctx, i) {
          if(_showHomeSkeleton&&list.isEmpty)return const _HomeSkeletonCard();
          final p = list[i];
          final card=InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => ProductDetailsPage(product: p, onAdd: () => _add(p)),
            )),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .65)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .12 : .045), blurRadius: 14, offset: const Offset(0, 5))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Stack(children: [
                    Positioned.fill(child: Container(
                      width: double.infinity,
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: p.imageUrl == null
                        ? const Icon(Icons.inventory_2_outlined, size: 52)
                        : (p.id==null
                            ? Image.network(p.imageUrl!,width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.inventory_2_outlined,size:52))
                            : Hero(
                                tag:'workly-product-${p.id}',
                                createRectTween:(begin,end)=>MaterialRectArcTween(begin:begin,end:end),
                                child:Image.network(p.imageUrl!,width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.inventory_2_outlined,size:52)),
                              )),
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
          return _animateHomeHandoff?_HomeHandoffFade(index:i,child:card):card;
        }, childCount: _showHomeSkeleton&&list.isEmpty?4:list.length),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: .68,
        ),
      ),
    ),
    SliverToBoxAdapter(child: list.isEmpty&&!loading ? const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No matching products found'))) : const SizedBox.shrink()),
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
                          ? ClipRRect(borderRadius:BorderRadius.circular(17),child:Image.network(categoryRows[index]['image_url'].toString(),width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Icon(_categoryIcon(c),size:58)))
                          : Icon(_categoryIcon(c),size:58),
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
    final countryCode=await _getCustomerCountryCode();
    final rows=await Supabase.instance.client.from('product_favorites')
      .select('products(id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles:seller_profiles_public!inner(pickup_country_code,store_name,district,logo_url),product_reviews(rating))')
      .eq('user_id',user.id).eq('products.seller_profiles.pickup_country_code',countryCode).order('created_at',ascending:false);
    return rows.map((r)=>r['products']).whereType<Map<String,dynamic>>()
      .map((r)=>FarmProduct.fromMap(r)).where((p)=>(p.availableQuantity??0)>0).toList();
  }
  Future<void> _add(FarmProduct p)async{
    final user=Supabase.instance.client.auth.currentUser;
    if(user==null||p.id==null)return;
    try{
      await Supabase.instance.client.from('cart_items').upsert({'user_id':user.id,'product_id':p.id,'quantity':1},onConflict:'user_id,product_id');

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

class _VelocityTilt extends StatefulWidget {
  const _VelocityTilt({required this.child});
  final Widget child;
  @override State<_VelocityTilt> createState()=>_VelocityTiltState();
}
class _VelocityTiltState extends State<_VelocityTilt> with TickerProviderStateMixin {
  late final AnimationController _x=AnimationController.unbounded(vsync:this)..addListener(_sync);
  late final AnimationController _y=AnimationController.unbounded(vsync:this)..addListener(_sync);
  double tiltX=0,tiltY=0,lastVelocityX=0,lastVelocityY=0;
  static const double _limit=.2094; // 12 degrees
  void _sync(){if(mounted)setState((){tiltX=_x.value;tiltY=_y.value;});}
  void _move(PointerEvent event){
    if(MediaQuery.of(context).disableAnimations)return;
    final size=context.size;
    if(size==null||size.isEmpty)return;
    // Let vertical page scrolling win; the listener never claims the gesture.
    if(event.delta.dy.abs()>event.delta.dx.abs()*1.25){
      _springBack();
      return;
    }
    _x.stop();_y.stop();
    final nx=((event.localPosition.dy/size.height)-.5)*_limit*-1;
    final ny=((event.localPosition.dx/size.width)-.5)*_limit;
    lastVelocityX=(-event.delta.dy/size.height*60*.55).clamp(-2.2,2.2);
    lastVelocityY=(event.delta.dx/size.width*60*.55).clamp(-2.2,2.2);
    _x.value=nx.clamp(-_limit,_limit);
    _y.value=ny.clamp(-_limit,_limit);
    if(mounted)setState((){tiltX=_x.value;tiltY=_y.value;});
  }
  void _springBack(){
    if(MediaQuery.of(context).disableAnimations){
      _x.value=0;_y.value=0;
      if(mounted)setState((){tiltX=0;tiltY=0;});
      return;
    }
    _x.animateWith(SpringSimulation(WorklyMotion.fingerSpring,_x.value,0,lastVelocityX));
    _y.animateWith(SpringSimulation(WorklyMotion.fingerSpring,_y.value,0,lastVelocityY));
    lastVelocityX=0;lastVelocityY=0;
  }
  @override void dispose(){_x.dispose();_y.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Listener(
    onPointerMove:_move,onPointerUp:(_)=>_springBack(),onPointerCancel:(_)=>_springBack(),
    child:Transform(
      alignment:Alignment.center,
      transform:Matrix4.identity()..setEntry(3,2,.0015)..rotateX(tiltX)..rotateY(tiltY),
      child:widget.child,
    ),
  );
}

class ProductMediaGallery extends StatefulWidget {
  const ProductMediaGallery({super.key,required this.images,required this.videoUrl,required this.placeholder,this.heroTag});
  final List<String> images; final String? videoUrl; final String placeholder; final String? heroTag;
  @override State<ProductMediaGallery> createState()=>_ProductMediaGalleryState();
}
class _ProductMediaGalleryState extends State<ProductMediaGallery>{
  final PageController controller=PageController(); int page=0;
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final total=widget.images.length+(widget.videoUrl?.isNotEmpty==true?1:0);
    if(total==0)return Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,child:Icon(Icons.inventory_2_outlined,size:80,color:Theme.of(context).colorScheme.onSurfaceVariant));
    return Stack(fit:StackFit.expand,children:[
      PageView.builder(controller:controller,itemCount:total,onPageChanged:(v)=>setState(()=>page=v),itemBuilder:(context,index){
        if(index<widget.images.length){
          final image=_VelocityTilt(child:Container(color:Theme.of(context).colorScheme.surfaceContainerHighest,child:Image.network(widget.images[index],fit:BoxFit.contain,width:double.infinity,errorBuilder:(_,__,___)=>Center(child:Icon(Icons.inventory_2_outlined,size:72,color:Theme.of(context).colorScheme.onSurfaceVariant)))));
          return index==0&&widget.heroTag!=null?Hero(tag:widget.heroTag!,createRectTween:(begin,end)=>MaterialRectArcTween(begin:begin,end:end),flightShuttleBuilder:(_,animation,direction,fromContext,toContext)=>FadeTransition(opacity:animation,child:toContext.widget),child:image):image;
        }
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
  bool favorite=false,loading=true,cartBusy=false,inCart=false;
  List<Map<String,dynamic>> reviews=[];
  @override void initState(){super.initState();_load();_loadCartStatus();}
  Future<void> _loadCartStatus() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || widget.product.id == null) return;
    try {
      final row = await Supabase.instance.client.from('cart_items').select('id')
          .eq('user_id', user.id).eq('product_id', widget.product.id!).maybeSingle();
      if (mounted) setState(() => inCart = row != null);
    } catch (_) {}
  }
  Future<void> _toggleCart() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign In To Update Your Cart.')));
      return;
    }
    if (widget.product.id == null || cartBusy) return;
    setState(() => cartBusy = true);
    try {
      if (inCart) {
        await Supabase.instance.client.from('cart_items').delete()
            .eq('user_id', user.id).eq('product_id', widget.product.id!);
        
      } else {
        await widget.onAdd();
        
      }
      if (mounted) setState(() => inCart = !inCart);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cart Update Failed: $error')));
    } finally {
      if (mounted) setState(() => cartBusy = false);
    }
  }
  Future<void> _load()async{
    if(!supabaseConfigured||widget.product.id==null){setState(()=>loading=false);return;}
    try{
      final rows=await Supabase.instance.client.from('product_reviews').select('id,rating,review_text,created_at').eq('product_id',widget.product.id!).order('created_at',ascending:false);
      final user=Supabase.instance.client.auth.currentUser;
      var isFav=false;
      if(user!=null){
        final fav=await Supabase.instance.client.from('product_favorites').select('product_id').eq('user_id',user.id).eq('product_id',widget.product.id!).maybeSingle();
        isFav=fav!=null;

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
    return _recedeUnderSheet(context, Scaffold(backgroundColor:Theme.of(context).scaffoldBackgroundColor,appBar:AppBar(title:const Text('Product details'),actions:[
      IconButton(onPressed:_toggleFavorite,icon:Icon(favorite?Icons.favorite:Icons.favorite_border,color:favorite?Colors.red:null))
    ]),body:ListView(padding:const EdgeInsets.only(bottom:18),children:[
      AspectRatio(aspectRatio:1,child:ProductMediaGallery(images:p.imageUrls.isNotEmpty?p.imageUrls:(p.imageUrl==null?const <String>[]:[p.imageUrl!]),videoUrl:p.videoUrl,placeholder:p.emoji,heroTag:p.id==null?null:'workly-product-${p.id}')),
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
          onPressed:cartBusy?null:_toggleCart,
          icon:Icon(inCart?Icons.remove_shopping_cart_outlined:Icons.shopping_cart_outlined),
          label:Text(cartBusy?'Please Wait':(inCart?'Remove Cart':'Add To Cart'),maxLines:1),
          style:OutlinedButton.styleFrom(minimumSize:const Size(0,54),side:BorderSide(color:Theme.of(context).colorScheme.primary,width:1.4),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
        )),
        const SizedBox(width:10),
        Expanded(child:FilledButton(
          onPressed:()async{await widget.onAdd();if(mounted)_openCartSheet(context);},
          style:FilledButton.styleFrom(backgroundColor:const Color(0xFFFFD600),foregroundColor:const Color(0xFF202020),minimumSize:const Size(0,54),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(16))),
          child:Text('Buy at ₹${unitPrice.toStringAsFixed(0)}',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w900)),
        )),
      ]),
    )),
  ));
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
          .select('id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles:seller_profiles_public!inner(pickup_country_code,store_name,district,logo_url)')
          .eq('status','active').gt('available_quantity',0)
          .eq('seller_profiles.pickup_country_code',await _getCustomerCountryCode())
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
  @override void dispose(){    WidgetsBinding.instance.removeObserver(this);
    debounce?.cancel();controller.dispose();focusNode.dispose();super.dispose();
  }
  @override Widget build(BuildContext context){
    final showSuggestions=_keyboardVisible&&!_searchSubmitted&&query.isNotEmpty&&suggestions.isNotEmpty;
    final colors=Theme.of(context).colorScheme;
    return _recedeUnderSheet(context, Scaffold(body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(12,8,12,12),child:TextField(
        controller:controller,focusNode:focusNode,textInputAction:TextInputAction.search,
        onSubmitted:(value){query=value.trim();_searchSubmitted=true;_search();FocusScope.of(context).unfocus();},
        decoration:InputDecoration(
          hintText:'Search Products, Brands And Categories',
          prefixIcon:const Icon(Icons.search),
          suffixIcon:Row(mainAxisSize:MainAxisSize.min,children:[
            const _WishlistHeaderButton(),
            IconButton(tooltip:'Cart',onPressed:()=>_openCartSheet(context),icon:const Icon(Icons.shopping_bag_outlined)),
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
    ]))));
  }
}

String _formatProductPrice(num value) {
  final whole=value.roundToDouble()==value.toDouble();
  return whole?'₹${value.toStringAsFixed(0)}':'₹${value.toStringAsFixed(2)}';
}

class _AnimatedNumberText extends StatelessWidget {
  const _AnimatedNumberText({required this.value,required this.style});
  final String value;
  final TextStyle style;
  @override Widget build(BuildContext context) {
    final reduce=MediaQuery.of(context).disableAnimations;
    final fontSize=style.fontSize??14;
    final chars=value.split('');
    return Semantics(
      label:value,
      child:ExcludeSemantics(
        child:Row(mainAxisSize:MainAxisSize.min,children:[
          for(var i=0;i<chars.length;i++)
            SizedBox(
              width:fontSize*.66,
              height:fontSize*1.35,
              child:ClipRect(
                child:AnimatedSwitcher(
                  duration:Duration(milliseconds:reduce?90:260),
                  switchInCurve:Curves.easeOutCubic,
                  switchOutCurve:Curves.easeInCubic,
                  transitionBuilder:(child,animation)=>reduce
                    ?FadeTransition(opacity:animation,child:child)
                    :SlideTransition(
                      position:Tween<Offset>(begin:const Offset(0,.85),end:Offset.zero).animate(animation),
                      child:FadeTransition(opacity:animation,child:child),
                    ),
                  layoutBuilder:(current,previous)=>Stack(
                    alignment:Alignment.center,
                    children:[...previous,current??const SizedBox.shrink()],
                  ),
                  child:Text(chars[i],key:ValueKey<String>('$i-${chars[i]}'),textAlign:TextAlign.center,style:style),
                ),
              ),
            ),
        ]),
      ),
    );
  }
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
        AnimatedSwitcher(
          duration:Duration(milliseconds:MediaQuery.of(context).disableAnimations?90:220),
          switchInCurve:Curves.easeOutCubic,
          transitionBuilder:(child,animation)=>FadeTransition(
            opacity:animation,
            child:SlideTransition(position:Tween<Offset>(begin:const Offset(0,0.22),end:Offset.zero).animate(animation),child:child),
          ),
          child:Row(mainAxisSize:MainAxisSize.min,children:[
            _AnimatedNumberText(
              value:_formatProductPrice(finalPrice),
              style:TextStyle(fontSize:compact?13:21,fontWeight:FontWeight.w900,color:const Color(0xFF176B3A),fontFeatures:const [FontFeature.tabularFigures()]),
            ),
            Text(' / ${product.unit}',style:TextStyle(fontSize:compact?13:21,fontWeight:FontWeight.w900,color:const Color(0xFF176B3A))),
          ]),
        ),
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
    unawaited(HapticFeedback.selectionClick());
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
      AnimatedSwitcher(
        duration:Duration(milliseconds:MediaQuery.of(context).disableAnimations?80:180),
        transitionBuilder:(child,animation)=>FadeTransition(opacity:animation,child:SlideTransition(position:Tween<Offset>(begin:const Offset(0,0.25),end:Offset.zero).animate(animation),child:child)),
        child:Text(quantity.toString(),key:ValueKey<int>(quantity),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w900,fontFeatures:[FontFeature.tabularFigures()])),
      ),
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

class _ProductFavoriteButtonState extends State<_ProductFavoriteButton> with SingleTickerProviderStateMixin {
  bool favorite=false,loading=true,saving=false;
  late final AnimationController _pulse=AnimationController(vsync:this,duration:const Duration(milliseconds:340));
  late final Animation<double> _pulseScale=TweenSequence<double>([
    TweenSequenceItem(tween:Tween<double>(begin:1,end:1.16).chain(CurveTween(curve:Curves.easeOutCubic)),weight:42),
    TweenSequenceItem(tween:Tween<double>(begin:1.16,end:1).chain(CurveTween(curve:Curves.easeOut)),weight:58),
  ]).animate(_pulse);
  @override void initState(){super.initState();_load();}
  @override void dispose(){_pulse.dispose();super.dispose();}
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
    final previous=favorite;
    final next=!previous;
    // Optimistic UI: the heart responds before the network round-trip.
    setState(() {favorite=next;saving=true;});
    if(next&&!MediaQuery.of(context).disableAnimations)_pulse.forward(from:0);
    try{
      final db=Supabase.instance.client;
      if(next){
        await db.from('product_favorites').upsert({'user_id':user.id,'product_id':widget.product.id},onConflict:'user_id,product_id');
      }else{
        await db.from('product_favorites').delete().eq('user_id',user.id).eq('product_id',widget.product.id!);
      }
      await _refreshWishlistCount();
      if(mounted)widget.onChanged?.call();
    }catch(e){
      if(mounted){
        setState(()=>favorite=previous);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Wishlist Update Failed. Please Try Again.')));
      }
    }finally{
      if(mounted)setState(()=>saving=false);
    }
  }
  @override Widget build(BuildContext context){
    final reduce=MediaQuery.of(context).disableAnimations;
    return IconButton(
      tooltip:favorite?'Remove From Wishlist':'Add To Wishlist',
      visualDensity:VisualDensity.compact,
      padding:const EdgeInsets.all(5),
      constraints:const BoxConstraints(minWidth:44,minHeight:44),
      onPressed:loading||saving?null:_toggle,
      icon:AnimatedBuilder(
        animation:_pulse,
        builder:(context,_)=>Transform.scale(
          scale:reduce?1:_pulseScale.value,
          child:Stack(alignment:Alignment.center,children:[
            Icon(Icons.favorite_border,size:23,color:Colors.white,
              shadows:const [Shadow(color:Colors.black54,blurRadius:4,offset:Offset(0,1))]),
            TweenAnimationBuilder<double>(
              tween:Tween<double>(begin:0,end:favorite?1:0),
              duration:Duration(milliseconds:reduce?90:220),
              curve:Curves.easeOutCubic,
              builder:(context,fill,_)=>ClipRect(
                child:Align(alignment:Alignment.bottomCenter,heightFactor:fill,
                  child:const Icon(Icons.favorite,size:23,color:Colors.red)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _MarketplaceProductCard extends StatelessWidget {
  const _MarketplaceProductCard({required this.product,required this.onTap});
  final FarmProduct product;
  final VoidCallback onTap;
  @override Widget build(BuildContext context){
    final colors=Theme.of(context).colorScheme;
    return WorklyPressable(child:InkWell(
      onTap:onTap,borderRadius:BorderRadius.circular(18),
      child:Container(clipBehavior:Clip.antiAlias,
        decoration:BoxDecoration(color:colors.surface,borderRadius:BorderRadius.circular(18),
          border:Border.all(color:Theme.of(context).dividerColor)),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Stack(children:[
            Positioned.fill(child:Container(width:double.infinity,color:colors.surfaceContainerHighest,
              alignment:Alignment.center,
              child:product.imageUrl==null?const Icon(Icons.inventory_2_outlined,size:52):
                (product.id==null
                  ?Image.network(product.imageUrl!,width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>const Icon(Icons.inventory_2_outlined,size:52))
                  :Hero(tag:'workly-product-${product.id}',createRectTween:(begin,end)=>MaterialRectArcTween(begin:begin,end:end),child:Image.network(product.imageUrl!,width:double.infinity,height:double.infinity,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Text(product.emoji,style:const TextStyle(fontSize:52))))))),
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
    ));
  }
}

double? _averageReviewRating(dynamic raw) { if(raw is! List||raw.isEmpty)return null; final v=raw.whereType<Map>().map((r)=>(r['rating'] as num?)?.toDouble()).whereType<double>().toList();return v.isEmpty?null:v.reduce((a,b)=>a+b)/v.length; }
int _compareProductRatings(FarmProduct a,FarmProduct b){final r=b.ratingAverage.compareTo(a.ratingAverage);return r!=0?r:b.reviewCount.compareTo(a.reviewCount);}
class _ProductRatingInline extends StatelessWidget{
 const _ProductRatingInline({required this.product});final FarmProduct product;
 @override Widget build(BuildContext context)=>Row(children:[const Icon(Icons.star_rounded,color:Color(0xFFFFB300),size:15),const SizedBox(width:3),Text(product.reviewCount==0?'No Reviews':'${product.ratingAverage.toStringAsFixed(1)} · ${product.reviewCount}',style:TextStyle(fontSize:10,fontWeight:FontWeight.w700,color:Theme.of(context).colorScheme.onSurfaceVariant))]);
}
class _HomeSkeletonBar extends StatelessWidget{
  const _HomeSkeletonBar({this.width=64,this.height=12});
  final double width,height;
  @override Widget build(BuildContext context)=>Container(width:width,height:height,decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(8)));
}
class _HomeSkeletonCard extends StatelessWidget{
  const _HomeSkeletonCard();
  @override Widget build(BuildContext context)=>Container(
    clipBehavior:Clip.antiAlias,
    decoration:BoxDecoration(color:Theme.of(context).colorScheme.surface,borderRadius:BorderRadius.circular(18),border:Border.all(color:Theme.of(context).dividerColor.withValues(alpha:.65))),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Expanded(child:Container(width:double.infinity,color:Theme.of(context).colorScheme.surfaceContainerHighest)),
      Padding(padding:const EdgeInsets.fromLTRB(10,9,10,10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const _HomeSkeletonBar(width:105,height:12),const SizedBox(height:9),
        const _HomeSkeletonBar(width:72,height:10),const SizedBox(height:8),
        const _HomeSkeletonBar(width:88,height:14),const SizedBox(height:8),
        Row(children:[for(var i=0;i<5;i++)Padding(padding:const EdgeInsets.only(right:4),child:Container(width:7,height:7,decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,shape:BoxShape.circle)))])
      ]))
    ])
  );
}
class _HomeCategorySkeletonStrip extends StatelessWidget{
  const _HomeCategorySkeletonStrip();
  @override Widget build(BuildContext context)=>SizedBox(height:92,child:ListView.separated(
    padding:const EdgeInsets.symmetric(horizontal:18),scrollDirection:Axis.horizontal,physics:const NeverScrollableScrollPhysics(),itemCount:5,
    separatorBuilder:(_,__)=>const SizedBox(width:12),
    itemBuilder:(context,index)=>const SizedBox(width:68,child:Column(children:[
      _HomeSkeletonBar(width:58,height:58),SizedBox(height:6),_HomeSkeletonBar(width:52,height:10)
    ]))
  ));
}
class _HomeHandoffFade extends StatefulWidget{
  const _HomeHandoffFade({required this.index,required this.child});
  final int index;final Widget child;
  @override State<_HomeHandoffFade> createState()=>_HomeHandoffFadeState();
}
class _HomeHandoffFadeState extends State<_HomeHandoffFade> with SingleTickerProviderStateMixin{
  late final AnimationController _controller=AnimationController(vsync:this,duration:const Duration(milliseconds:200));
  Timer? _delay;
  @override void initState(){
    super.initState();
    _delay=Timer(Duration(milliseconds:widget.index*50),(){if(mounted)_controller.forward();});
  }
  @override void dispose(){_delay?.cancel();_controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>FadeTransition(opacity:CurvedAnimation(parent:_controller,curve:Curves.easeOut),child:widget.child);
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

IconData _categoryIcon(String category) {
  switch(category.toLowerCase()) {
    case 'grains': return Icons.grain;
    case 'pulses': return Icons.spa_outlined;
    case 'fruits': return Icons.eco_outlined;
    case 'vegetables': return Icons.local_florist_outlined;
    case 'oilseeds': return Icons.spa_outlined;
    case 'spices': return Icons.local_fire_department_outlined;
    default: return Icons.category_outlined;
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
          .select('id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles:seller_profiles_public!inner(pickup_country_code,store_name,district,logo_url)')
          .eq('status', 'active')
          .gt('available_quantity', 0)
          .eq('seller_profiles.pickup_country_code', await _getCustomerCountryCode())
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
      barrierColor: Colors.transparent,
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

    return _recedeUnderSheet(context, Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.agriculture, color: Color(0xFF176B3A), size: 28),
          SizedBox(width: 8),
          Text('WORKLY MART', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.4)),
        ]),
        actions: [
          IconButton(
            onPressed: () => _openCartSheet(context),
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
    ));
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
            const Text('Shop By Category', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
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
            const Expanded(child: Text('Popular Products', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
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


class _CheckoutTotalRow extends StatelessWidget {
  const _CheckoutTotalRow({required this.label, required this.value, this.valueColor});
  final String label;
  final double value;
  final Color? valueColor;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
      _AnimatedNumberText(
        value:'${value < 0 ? '-₹' : '₹'}${value.abs().toStringAsFixed(2)}',
        style:TextStyle(
          fontWeight:FontWeight.w800,
          color:valueColor,
          fontFeatures:const [FontFeature.tabularFigures()],
          decoration:(label=='Product Price'&&valueColor==Colors.grey)||
              (label=='Delivery Charge'&&valueColor==Colors.grey)
              ?TextDecoration.lineThrough
              :TextDecoration.none,
        ),
      ),
    ]),
  );
}

Widget _recedeUnderSheet(BuildContext context,Widget child) {
  final routeAnimation=ModalRoute.of(context)?.secondaryAnimation;
  final listenable=routeAnimation==null
      ?_cartSheetProgress
      :Listenable.merge([routeAnimation,_cartSheetProgress]);
  return AnimatedBuilder(
    animation:listenable,
    builder:(context,_) {
      final routeProgress=Curves.easeOutCubic.transform(
        (routeAnimation?.value??0).clamp(0.0,1.0).toDouble(),
      );
      // Sheet progress is deliberately linear: the background follows the user's drag.
      final progress=routeProgress>_cartSheetProgress.value
          ?routeProgress
          :_cartSheetProgress.value;
      final receded=ClipRRect(
        borderRadius:BorderRadius.circular(24*progress),
        child:Stack(fit:StackFit.expand,children:[
          child,
          if(progress>0)Positioned.fill(child:IgnorePointer(
            child:ColoredBox(color:Colors.black.withValues(alpha:0.18*progress)),
          )),
        ]),
      );
      if(MediaQuery.of(context).disableAnimations)return receded;
      return Transform.scale(scale:1-0.08*progress,child:receded);
    },
  );
}

Future<void> _openCartSheet(BuildContext context) async {
  final sheetController=DraggableScrollableController();
  void syncSheetProgress() {
    if(!sheetController.isAttached)return;
    _cartSheetProgress.value=((sheetController.size-0.56)/(0.94-0.56))
        .clamp(0.0,1.0).toDouble();
  }
  sheetController.addListener(syncSheetProgress);
  _cartSheetProgress.value=0;
  try {
    await showModalBottomSheet<void>(
      context:context,
      isScrollControlled:true,
      useSafeArea:true,
      backgroundColor:Colors.transparent,
      barrierColor:Colors.transparent,
      builder:(sheetContext)=>DraggableScrollableSheet(
        controller:sheetController,
        expand:false,
        initialChildSize:0.94,
        minChildSize:0.56,
        maxChildSize:0.98,
        snap:true,
        snapSizes:const [0.56,0.94],
        shouldCloseOnMinExtent:true,
        builder:(context,scrollController) {
          WidgetsBinding.instance.addPostFrameCallback((_)=>syncSheetProgress());
          return ClipRRect(
            borderRadius:const BorderRadius.vertical(top:Radius.circular(24)),
            child:_CartPage(scrollController:scrollController),
          );
        },
      ),
    );
  } finally {
    sheetController.removeListener(syncSheetProgress);
    sheetController.dispose();
    _cartSheetProgress.value=0;
  }
}

class _CartLoadingSkeleton extends StatelessWidget {
  const _CartLoadingSkeleton();
  @override
  Widget build(BuildContext context) {
    final colors=Theme.of(context).colorScheme;
    return ListView(
      padding:const EdgeInsets.all(16),
      children:List.generate(3,(index)=>Container(
        height:116,
        margin:const EdgeInsets.only(bottom:12),
        padding:const EdgeInsets.all(12),
        decoration:BoxDecoration(
          color:colors.surface,
          borderRadius:BorderRadius.circular(16),
          border:Border.all(color:Theme.of(context).dividerColor.withValues(alpha:.6)),
        ),
        child:Row(children:[
          Container(width:88,height:88,decoration:BoxDecoration(
            color:colors.surfaceContainerHighest,borderRadius:BorderRadius.circular(12),
          )),
          const SizedBox(width:12),
          Expanded(child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,
            mainAxisAlignment:MainAxisAlignment.center,
            children:[
              Container(width:150,height:12,decoration:BoxDecoration(color:colors.surfaceContainerHighest,borderRadius:BorderRadius.circular(8))),
              const SizedBox(height:10),
              Container(width:92,height:12,decoration:BoxDecoration(color:colors.surfaceContainerHighest,borderRadius:BorderRadius.circular(8))),
              const SizedBox(height:12),
              Container(width:74,height:26,decoration:BoxDecoration(color:colors.surfaceContainerHighest,borderRadius:BorderRadius.circular(8))),
            ],
          )),
        ]),
      )),
    );
  }
}

class _CartPage extends StatefulWidget {
  const _CartPage({this.scrollController});
  final ScrollController? scrollController;
  @override
  State<_CartPage> createState() => _CartPageState();
}
class _CartPageState extends State<_CartPage> {
  late Future<List<Map<String, dynamic>>> cartFuture;
  FarmProduct? _lastPurchasedProduct;
  bool _checkoutBusy=false,_paymentPending=false,_checkoutDone=false,_canRetryRazorpayPayment=false;
  String? _activeRazorpayOrderId;
  String? _activeRazorpayPaymentKey;
  final SingleFlightAction _checkoutAction = SingleFlightAction();
  final Razorpay _razorpay = Razorpay();
  @override
  void initState() {
    super.initState();
    cartFuture = _loadCart();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    _recoverPendingRazorpayPayment();
  }
  @override
  void dispose() { _razorpay.clear(); super.dispose(); }
  Future<void> _markRazorpayOrderPaid(String orderId) async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() {_paymentPending=false;_checkoutDone=true;_canRetryRazorpayPayment=false;});
    await prefs.remove('workly_pending_razorpay_order');
    await prefs.remove('workly_pending_razorpay_key');
    if (orderId.isNotEmpty) await _autoBookDelivery(orderId);
    _refresh();
    _openPurchasedProduct();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Payment Confirmed. Order Placed Successfully!'),
    ));
  }

  Future<Map<String, dynamic>> _checkRazorpayPaymentStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final orderId = _activeRazorpayOrderId ?? prefs.getString('workly_pending_razorpay_order');
    final paymentKey = _activeRazorpayPaymentKey ?? prefs.getString('workly_pending_razorpay_key');
    if (orderId == null || paymentKey == null) {
      return {'status':'checking','checking':true,'message':'Payment reference is unavailable. Do not pay again; check My Orders.'};
    }
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return {'status':'checking','checking':true};
    try {
      final response = await http.post(
        Uri.parse('$supabaseUrl/functions/v1/razorpay-payments/payment-status'),
        headers: {
          'Authorization': 'Bearer ${session.accessToken}',
          'apikey': supabasePublishableKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'order_id':orderId,'idempotency_key':paymentKey}),
      );
      final decoded = jsonDecode(response.body);
      final payload = decoded is Map ? Map<String, dynamic>.from(decoded) : <String,dynamic>{};
      if (payload['paid'] == true || payload['status'] == 'paid') {
        await _markRazorpayOrderPaid(orderId);
      } else if ((payload['status'] == 'failed' || payload['status'] == 'ready') && payload['can_retry'] == true) {
        if (mounted) setState(() {_paymentPending=false;_canRetryRazorpayPayment=true;});
      } else {
        if (mounted) setState(() {_paymentPending=true;_canRetryRazorpayPayment=false;});
      }
      return payload;
    } catch (_) {
      if (mounted) setState(() => _paymentPending=true);
      return {'status':'checking','checking':true,'message':'Network status is uncertain. Do not pay again.'};
    }
  }

  Future<void> _recoverPendingRazorpayPayment() async {
    final prefs = await SharedPreferences.getInstance();
    final orderId = prefs.getString('workly_pending_razorpay_order');
    final paymentKey = prefs.getString('workly_pending_razorpay_key');
    if (orderId == null || paymentKey == null || !mounted) return;
    _activeRazorpayOrderId = orderId;
    _activeRazorpayPaymentKey = paymentKey;
    setState(() => _paymentPending=true);
    await _checkRazorpayPaymentStatus();
  }

  Future<void> _handlePaymentSuccess(PaymentSuccessResponse response) async {
    if (!mounted) return;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null || response.paymentId == null || response.orderId == null || response.signature == null) {
      await _checkRazorpayPaymentStatus();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Payment status is being checked. Do not pay again.'),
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
      final decoded = jsonDecode(result.body);
      final payload = decoded is Map ? Map<String, dynamic>.from(decoded) : <String,dynamic>{};
      if (result.statusCode >= 200 && result.statusCode < 300 && payload['verified'] == true) {
        await _markRazorpayOrderPaid(payload['order_id']?.toString() ?? _activeRazorpayOrderId ?? '');
      } else {
        final status = await _checkRazorpayPaymentStatus();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(status['message']?.toString() ?? 'Payment verification is pending. Do not pay again.'),
        ));
      }
    } catch (_) {
      final status = await _checkRazorpayPaymentStatus();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(status['message']?.toString() ?? 'Payment verification is pending. Do not pay again.'),
      ));
    }
    _refresh();
  }

  Future<void> _handlePaymentError(PaymentFailureResponse response) async {
    if (!mounted) return;
    setState(() => _paymentPending=true);
    final status = await _checkRazorpayPaymentStatus();
    if (!mounted) return;
    if (status['status'] == 'failed' && status['can_retry'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Razorpay confirmed the attempt failed. You can retry using the same order.'),
      ));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(status['message']?.toString() ?? 'Payment status is being checked. Do not pay again.'),
      ));
    }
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
        .select('id,quantity,products(id,seller_id,name,description,price,unit,available_quantity,image_paths,video_url,discount_percent,categories(name),seller_profiles:seller_profiles_public(store_name,district,logo_url))').order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
  void _openPurchasedProduct() {
    final product = _lastPurchasedProduct;
    if (!mounted || product == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ProductDetailsPage(
        product: product,
        onAdd: () async {
          final user = Supabase.instance.client.auth.currentUser;
          if (user == null || product.id == null) return;
          await Supabase.instance.client.from('cart_items').upsert(
            {'user_id': user.id, 'product_id': product.id, 'quantity': 1},
            onConflict: 'user_id,product_id',
          );
        },
      ),
    ));
  }

  Future<void> _autoBookDelivery(String orderId) async {
    try {
      final response = await Supabase.instance.client.functions.invoke('shiprocket-api', body: {
        'action': 'create_shipment',
        'order_id': orderId,
      });
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      if (response.status < 200 || response.status >= 300) {
        throw Exception(data['error'] ?? 'Automatic Delivery Booking Is Pending');
      }
      final shipments = data['shipments'] is List ? data['shipments'] as List : [];
      if (shipments.isEmpty) throw Exception('No Delivery Parcels Were Created For This Order.');
      final awbPending = shipments.whereType<Map>().where((row) =>
          row['awb_code'] == null || row['awb_code'].toString().isEmpty).toList();
      if (awbPending.isNotEmpty) {
        throw Exception('Shipment Is Created, But AWB Assignment Is Still Pending.');
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order Is Confirmed. Automatic Delivery Booking Needs Attention: $e')),
      );
    }
  }

  void _refresh() {
    if (mounted) setState(() => cartFuture = _loadCart());
  }

  Future<void> _changeQuantity(String id, num quantity) async {
    try {
      if (quantity <= 0) {
        await Supabase.instance.client.from('cart_items').delete().eq('id', id);
      } else {
        await Supabase.instance.client.from('cart_items').update({'quantity': quantity}).eq('id', id);
      }
      _refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cart Update Failed: $e')),
      );
    }
  }

  Future<void> _checkout() async {
    if (_paymentPending || _checkoutDone) return;
    await _checkoutAction.run(() async {
      if (!mounted) return;
      setState(() => _checkoutBusy = true);
      try {
        await _runCheckout();
      } finally {
        if (mounted) setState(() => _checkoutBusy = false);
      }
    });
  }

  Future<void> _runCheckout() async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;

    final prefs = await SharedPreferences.getInstance();
    final pendingKeyName = 'workly_pending_order_${user.id}';
    final pendingKey = prefs.getString(pendingKeyName);
    if (pendingKey != null) {
      try {
        final replay = await db.functions.invoke('place-order', body: {
          'action': 'replay',
          'idempotency_key': pendingKey,
        });
        final replayBody = replay.data is Map
            ? Map<String, dynamic>.from(replay.data as Map)
            : <String, dynamic>{};
        if (replay.status < 200 || replay.status >= 300) {
          throw Exception(replayBody['error']?.toString() ?? 'Could not recover the previous order result.');
        }
        if (replayBody['found'] == true) {
          final orderId = replayBody['order_id']?.toString() ?? '';
          final paymentMethod = replayBody['payment_method']?.toString() ?? '';
          if (orderId.isEmpty || !['cod', 'razorpay'].contains(paymentMethod)) {
            throw Exception('The saved order result is incomplete. Contact Workly Mart support before paying again.');
          }
          await prefs.remove(pendingKeyName);
          if (paymentMethod == 'cod') {
            if (mounted) setState(() => _checkoutDone = true);
            await _autoBookDelivery(orderId);
            _refresh();
            _openPurchasedProduct();
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Order Placed Successfully!'),
            ));
          } else {
            final savedOrder = await db.from('orders')
                .select('delivery_address')
                .eq('id', orderId)
                .eq('customer_id', user.id)
                .single();
            final savedAddress = savedOrder['delivery_address'] is Map
                ? Map<String, dynamic>.from(savedOrder['delivery_address'] as Map)
                : <String, dynamic>{};
            if (mounted) setState(() => _paymentPending = true);
            await _startRazorpayPayment(orderId, savedAddress['phone']?.toString() ?? '');
            _refresh();
          }
          return;
        }
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Previous Order Recovery: $error. Retry without creating a new order.'),
        ));
        return;
      }
    }
    // Fetch cart, saved addresses and profile together to avoid serial network waits.
    final initialData = await Future.wait<dynamic>([
      db.from('cart_items')
          .select('quantity,products(id,seller_id,name,description,price,unit,status,available_quantity,image_paths,video_url,discount_percent,categories(name),shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,seller_profiles:seller_profiles_public!inner(pickup_country_code,store_name,district,logo_url))')
          .eq('user_id', user.id),
      db.from('customer_addresses').select('*').eq('user_id', user.id)
          .order('is_default', ascending: false).order('created_at', ascending: false),
      db.from('profiles').select('full_name,phone').eq('id', user.id).maybeSingle(),
    ]);
    final shippingRows = List<Map<String, dynamic>>.from(initialData[0] as List);
    final allAddresses = List<Map<String, dynamic>>.from(initialData[1] as List);
    final profile = initialData[2] as Map<String, dynamic>?;
    final unavailableRows = shippingRows.where((row) {
      final product = row['products'] is Map ? Map<String, dynamic>.from(row['products'] as Map) : <String, dynamic>{};
      final status = product['status']?.toString();
      final stock = (product['available_quantity'] as num?)?.toInt() ?? 0;
      final requested = (row['quantity'] as num?)?.toInt() ?? 0;
      return status != 'active' || stock < requested;
    }).toList();
    if (unavailableRows.isNotEmpty) {
      final details = unavailableRows.map((row) {
        final product = row['products'] is Map ? Map<String, dynamic>.from(row['products'] as Map) : <String, dynamic>{};
        final stock = (product['available_quantity'] as num?)?.toInt() ?? 0;
        final requested = (row['quantity'] as num?)?.toInt() ?? 0;
        return '${product['name'] ?? 'Product'} (Available: $stock, In Cart: $requested)';
      }).join('\\n');
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Product Stock Updated'),
            content: Text('Please Update Your Cart Before Checkout.\\n\\n$details'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
          ),
        );
      }
      _refresh();
      return;
    }
    final cartCountryMismatch = shippingRows.where((row) {
      final product = row['products'] is Map ? Map<String, dynamic>.from(row['products'] as Map) : <String, dynamic>{};
      final sellerProfile = product['seller_profiles'] is Map ? Map<String, dynamic>.from(product['seller_profiles'] as Map) : <String, dynamic>{};
      return (sellerProfile['pickup_country_code'] ?? 'IN').toString().toUpperCase() != 'IN';
    }).toList();
    if (cartCountryMismatch.isNotEmpty) {
      final names = cartCountryMismatch.map((row) => (row['products'] as Map?)?['name']?.toString() ?? 'Product').toSet().join(', ');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Delivery Is Not Available For These Products In India: $names'),
      ));
      return;
    }
    final missingShipping = shippingRows.where((row) {      final product = row['products'] is Map ? Map<String, dynamic>.from(row['products'] as Map) : <String, dynamic>{};
      return ['shipping_weight_kg', 'shipping_length_cm', 'shipping_breadth_cm', 'shipping_height_cm']
          .any((key) => (num.tryParse(product[key]?.toString() ?? '') ?? 0) <= 0);
    }).toList();
    if (missingShipping.isNotEmpty) {
      final names = missingShipping.map((row) =>
          (row['products'] is Map ? (row['products'] as Map)['name'] : 'Product')?.toString() ?? 'Product')
          .toSet().join(', ');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Delivery Details Missing For: ${names}. Please Ask The Seller To Update Product Shipping Details Before Checkout.'),
      ));
      return;
    }
    final rows = allAddresses.where((row) => (row['country_code'] ?? 'IN').toString().toUpperCase() == 'IN').toList();
    String? selectedId = rows.isEmpty ? null : rows.first['id'].toString();
    bool adding = rows.isEmpty;
    bool makeDefault = rows.isEmpty;
    String paymentMethod = 'cod';
    final label = TextEditingController(text: 'Home');
    final name = TextEditingController();
    final phone = TextEditingController();
    final line1 = TextEditingController();
    final line2 = TextEditingController();
    final landmark = TextEditingController();
    final city = TextEditingController();
    final district = TextEditingController();
    final state = TextEditingController();
    final pin = TextEditingController();
    name.text = (profile?['full_name'] ?? '').toString();
    phone.text = (profile?['phone'] ?? '').toString();
    var preparingSummary = false;
    try {
      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Dialog.fullscreen(
            child: Scaffold(
              appBar: AppBar(
                automaticallyImplyLeading: false,
                title: const Text('Delivery Address'),
                actions: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              body: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (rows.isNotEmpty && !adding) ...[
                        const Text('Choose A Saved Address', style: TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: selectedId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Saved Address', border: OutlineInputBorder()),
                          items: rows.map((row) => DropdownMenuItem(
                            value: row['id'].toString(),
                            child: Text('${row['label']} • ${row['recipient_name']} • ${row['pincode']}', overflow: TextOverflow.ellipsis),
                          )).toList(),
                          onChanged: (value) { if(value!=null)unawaited(HapticFeedback.selectionClick()); setDialogState(() => selectedId = value); },
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => setDialogState(() => adding = true),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Another Address'),
                        ),
                      ],
                      if (adding) ...[
                        const InputDecorator(
                          decoration: InputDecoration(labelText: 'Country', border: OutlineInputBorder()),
                          child: Text('India (+91)'),
                        ),
                        const SizedBox(height: 10),
                        if (rows.isNotEmpty) TextButton.icon(
                          onPressed: () => setDialogState(() => adding = false),
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Choose Saved Address'),
                        ),
                        TextField(controller: label, decoration: const InputDecoration(labelText: 'Address Label (Home / Work)')),
                        TextField(controller: name, decoration: const InputDecoration(labelText: 'Full Name')),
                        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number (10 Digits)')),
                        TextField(controller: line1, decoration: const InputDecoration(labelText: 'House / Street / Village')),
                        TextField(controller: line2, decoration: const InputDecoration(labelText: 'Area / Address Line 2 (Optional)')),
                        TextField(controller: landmark, decoration: const InputDecoration(labelText: 'Landmark (Optional)')),
                        TextField(controller: city, decoration: const InputDecoration(labelText: 'City')),
                        TextField(controller: district, decoration: const InputDecoration(labelText: 'District')),
                        TextField(controller: state, decoration: const InputDecoration(labelText: 'State')),
                        TextField(controller: pin, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '6-Digit PIN Code')),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: makeDefault,
                          onChanged: (value) => setDialogState(() => makeDefault = value ?? false),
                          title: const Text('Save As Default Address'),
                        ),
                      ],
                      const SizedBox(height: 20),
                      const Text('Payment Method', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'cod',
                        groupValue: paymentMethod,
                        onChanged: (value) { unawaited(HapticFeedback.selectionClick()); setDialogState(() => paymentMethod = value!); },
                        title: const Text('Cash On Delivery'),
                      ),
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'razorpay',
                        groupValue: paymentMethod,
                        onChanged: (value) { unawaited(HapticFeedback.selectionClick()); setDialogState(() => paymentMethod = value!); },
                        title: const Text('Online Payment • UPI / Cards / Netbanking'),
                      ),
                    ],
                  ),
                ),
              ),
              bottomNavigationBar: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: Row(
                    children: [
                      Expanded(child: TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      )),
                      const SizedBox(width: 12),
                      Expanded(flex: 2, child: FilledButton(
                        onPressed: () {
                          if (adding) {
                            final validPhone = RegExp(r'^[0-9]{10}$').hasMatch(phone.text.trim());
                            final validPin = RegExp(r'^[0-9]{6}$').hasMatch(pin.text.trim());
                            if (name.text.trim().isEmpty || !validPhone || line1.text.trim().isEmpty ||
                                city.text.trim().isEmpty || state.text.trim().isEmpty || !validPin) {
                              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                                content: Text('Please Enter A Valid 10-Digit Mobile Number And Complete Address With 6-Digit PIN.'),
                              ));
                              return;
                            }
                            Navigator.pop(ctx, {'new': true, 'payment': paymentMethod});
                          } else if (selectedId != null) {
                            Navigator.pop(ctx, {'id': selectedId, 'payment': paymentMethod});
                          } else {
                            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                              content: Text('Select Or Add An India Delivery Address.'),
                            ));
                          }
                        },
                        child: Text(paymentMethod == 'cod' ? 'Place COD Order' : 'Continue To Payment'),
                      )),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (result == null) return;
      preparingSummary = true;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: const Text('Delivery Address'),
            ),
            body: const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 18),
                    Text('Preparing Your Order Summary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                    SizedBox(height: 8),
                    Text('Checking Delivery Charges. Please Wait.', textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      Map<String, dynamic> addressData;
      if (result['new'] == true) {
        if (makeDefault) await db.from('customer_addresses').update({'is_default': false}).eq('user_id', user.id);
        final inserted = await db.from('customer_addresses').insert({
          'user_id': user.id,
          'label': label.text.trim().isEmpty ? 'Home' : label.text.trim(),
          'recipient_name': name.text.trim(), 'phone': phone.text.trim(),
          'address_line1': line1.text.trim(), 'address_line2': line2.text.trim(),
          'landmark': landmark.text.trim(), 'city': city.text.trim(), 'district': district.text.trim(),
          'state': state.text.trim(), 'pincode': pin.text.trim(),
          'country_name': 'India', 'country_code': 'IN', 'phone_country_code': '91',
          'is_default': makeDefault,
        }).select().single();
        addressData = Map<String, dynamic>.from(inserted);
      } else {
        addressData = rows.firstWhere((row) => row['id'].toString() == result['id']);
      }
      final savedAddressLine = [addressData['address_line1'], addressData['address_line2'], addressData['landmark']]
          .where((value) => value != null && value.toString().trim().isNotEmpty).join(', ');
      final snapshot = {
        'name': addressData['recipient_name'], 'recipient_name': addressData['recipient_name'],
        'phone': addressData['phone'],
        'address': savedAddressLine,
        'address_line1': addressData['address_line1'], 'address_line2': addressData['address_line2'],
        'landmark': addressData['landmark'],
        'city': addressData['city'], 'district': addressData['district'] ?? addressData['city'],
        'state': addressData['state'], 'pincode': addressData['pincode'],
        'country': 'India', 'country_name': 'India', 'country_code': 'IN', 'phone_country_code': '91',
      };
      final session = db.auth.currentSession;
      if (session == null) throw Exception('Sign In Again Before Checking Delivery Rates.');
      final rateResponse = await http.post(
        Uri.parse('$supabaseUrl/functions/v1/shiprocket-rate-quote'),
        headers: {'Authorization': 'Bearer ${session.accessToken}', 'apikey': supabasePublishableKey, 'Content-Type': 'application/json'},
        body: jsonEncode({'delivery_pincode': snapshot['pincode'], 'delivery_country_code': 'IN', 'payment_method': result['payment']}),
      );
      final rateBody = jsonDecode(rateResponse.body) as Map<String, dynamic>;
      if (rateResponse.statusCode < 200 || rateResponse.statusCode >= 300) {
        throw Exception(rateBody['error']?.toString() ?? 'Could Not Calculate Delivery Charge.');
      }
      final rates = rateBody['rates'] is List ? rateBody['rates'] as List : [];
      if (preparingSummary && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        preparingSummary = false;
      }
      final split = rateBody['delivery_cost_split'] is Map ? rateBody['delivery_cost_split'] as Map : const {'customer_percent':25,'seller_percent':50,'workly_mart_percent':25};
      final customerPercent = (split['customer_percent'] as num?)?.toString() ?? '25';
      final sellerPercent = (split['seller_percent'] as num?)?.toString() ?? '50';
      final worklyMartPercent = (split['workly_mart_percent'] as num?)?.toString() ?? '25';
      double originalSubtotal = 0;
      double subtotal = 0;
      for (final row in shippingRows) {
        final product = row['products'] is Map ? Map<String, dynamic>.from(row['products'] as Map) : <String, dynamic>{};
        final price = (product['price'] as num?)?.toDouble() ?? 0;
        final quantity = (row['quantity'] as num?)?.toDouble() ?? 0;
        final discount = ((product['discount_percent'] as num?)?.toDouble() ?? 0).clamp(0, 100);
        originalSubtotal += price * quantity;
        subtotal += price * (1 - discount / 100) * quantity;
      }
      final discountTotal = originalSubtotal - subtotal;
      if (shippingRows.isNotEmpty) {
        final first = shippingRows.first['products'];
        if (first is Map) _lastPurchasedProduct = FarmProduct.fromMap(Map<String, dynamic>.from(first));
      }
      final deliveryEtas = rates.whereType<Map>().toList();
      double? maxDeliveryHours;
      int? maxDeliveryDays;
      DateTime? explicitDeliveryDate;
      for (final etaRow in deliveryEtas) {
        final hours = (etaRow['estimated_delivery_hours'] as num?)?.toDouble();
        if (hours != null && hours >= 0) {
          maxDeliveryHours = maxDeliveryHours == null ? hours : (hours > maxDeliveryHours ? hours : maxDeliveryHours);
        }
        final etaText = etaRow['estimated_delivery']?.toString().trim() ?? '';
        if (etaText.isNotEmpty) {
          final parsedDate = DateTime.tryParse(etaText);
          if (parsedDate != null) {
            if (explicitDeliveryDate == null || parsedDate.isAfter(explicitDeliveryDate)) {
              explicitDeliveryDate = parsedDate;
            }
          } else {
            final dayMatches = RegExp(r'\d+').allMatches(etaText).map((m) => int.tryParse(m.group(0)!) ?? 0).where((n) => n > 0).toList();
            if (dayMatches.isNotEmpty) {
              final days = dayMatches.reduce((a, b) => a > b ? a : b);
              maxDeliveryDays = maxDeliveryDays == null ? days : (days > maxDeliveryDays ? days : maxDeliveryDays);
            }
          }
        }
      }
      final estimatedDeliveryDate = explicitDeliveryDate ??
          (maxDeliveryHours != null
              ? DateTime.now().add(Duration(hours: maxDeliveryHours.ceil()))
              : maxDeliveryDays != null
                  ? DateTime.now().add(Duration(days: maxDeliveryDays))
                  : null);
      final monthNames = const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final estimatedDeliveryLabel = estimatedDeliveryDate == null
          ? 'Date Will Be Confirmed'
          : '${estimatedDeliveryDate.day} ${monthNames[estimatedDeliveryDate.month - 1]} ${estimatedDeliveryDate.year}';
      final customerDelivery = (rateBody['customer_delivery_fee'] as num?)?.toDouble() ?? 0;
      final deliveryCharge = (rateBody['total_courier_estimate'] as num?)?.toDouble() ?? customerDelivery;
      final deliveryDiscount = (deliveryCharge - customerDelivery).clamp(0.0, double.infinity).toDouble();
      final deliveryDiscountPercent = deliveryCharge > 0
          ? (deliveryDiscount / deliveryCharge * 100)
          : 0.0;
      final totalSavings = discountTotal + deliveryDiscount;
      final totalPay = subtotal + customerDelivery;
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: const Text('Order Summary'),
              actions: [IconButton(onPressed: () => Navigator.pop(dialogContext, false), icon: const Icon(Icons.close))],
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: [
                  const Text('Your Items', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.local_shipping_outlined, color: Color(0xFF176B3A)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Estimated Delivery Date',
                                    style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600)),
                                Text(estimatedDeliveryLabel,
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                          const Icon(Icons.calendar_today_outlined, size: 18),
                        ],
                      ),
                    ),
                  ),
                  for (final row in shippingRows)
                    Builder(builder: (context) {
                      final product = row['products'] is Map ? Map<String, dynamic>.from(row['products'] as Map) : <String, dynamic>{};
                      final quantity = (row['quantity'] as num?)?.toDouble() ?? 0;
                      final price = (product['price'] as num?)?.toDouble() ?? 0;
                      final discount = ((product['discount_percent'] as num?)?.toDouble() ?? 0).clamp(0, 100);
                      final finalPrice = price * (1 - discount / 100);
                      final images = product['image_paths'] is List ? product['image_paths'] as List : const [];
                      final imageUrl = images.isNotEmpty ? images.first.toString() : '';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 66, height: 66,
                                child: imageUrl.isEmpty
                                    ? const ColoredBox(color: Color(0xFFE8EEE8), child: Icon(Icons.shopping_bag_outlined))
                                    : Image.network(imageUrl, fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFFE8EEE8), child: Icon(Icons.shopping_bag_outlined))),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(product['name']?.toString() ?? 'Product', maxLines: 2, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('Qty: ${quantity.toStringAsFixed(quantity % 1 == 0 ? 0 : 2)}'),
                            ])),
                            Text(
                              '₹${(price * quantity).toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.w900),
                            ),
                          ]),
                        ),
                      );
                    }),
                  const Divider(height: 24),
                  _CheckoutTotalRow(
                    label: 'Product Price',
                    value: originalSubtotal,
                    valueColor: discountTotal > 0 ? Colors.grey : null,
                  ),
                  if (discountTotal > 0) ...[
                    _CheckoutTotalRow(
                      label: 'Discount Price',
                      value: subtotal,
                      valueColor: const Color(0xFF23834A),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Discount'),
                        Text(
                          '${(discountTotal / originalSubtotal * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(
                            color: Color(0xFF23834A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                  _CheckoutTotalRow(
                    label: 'Delivery Charge',
                    value: deliveryCharge,
                    valueColor: deliveryDiscount > 0 ? Colors.grey : null,
                  ),
                  if (deliveryDiscount > 0) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Delivery Discount'),
                        Text(
                          '${deliveryDiscountPercent.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            color: Color(0xFF23834A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                  _CheckoutTotalRow(
                    label: 'Delivery Discount Price',
                    value: customerDelivery,
                    valueColor: const Color(0xFF23834A),
                  ),
                  _CheckoutTotalRow(
                    label: 'You Save',
                    value: totalSavings,
                    valueColor: const Color(0xFF23834A),
                  ),
                  const Divider(height: 24),
                  Row(children: [
                    const Expanded(child: Text('Total Pay', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900))),
                    Text(customerDelivery <= 0
                        ? '₹${subtotal.toStringAsFixed(2)}'
                        : '₹${totalPay.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  ]),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Row(children: [
                  Expanded(child: TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel'))),
                  const SizedBox(width: 12),
                  Expanded(flex: 2, child: HoldToConfirmButton(
                    label:'Continue • ₹${totalPay.toStringAsFixed(2)}',
                    onConfirm:() async {Navigator.pop(dialogContext,true);},
                  )),
                ]),
              ),
            ),
          ),
        ),
      );
      if (accepted != true) return;
      final orderKey = prefs.getString(pendingKeyName) ?? _newCheckoutIdempotencyKey();
      await prefs.setString(pendingKeyName, orderKey);
      final orderResponse = await db.functions.invoke('place-order', body: {
        'delivery_address': snapshot,
        'payment_method': result['payment'],
        'delivery_quote': rateBody,
        'idempotency_key': orderKey,
      });
      final orderBody = orderResponse.data is Map
          ? Map<String, dynamic>.from(orderResponse.data as Map)
          : <String, dynamic>{};
      if (orderResponse.status < 200 || orderResponse.status >= 300) {
        throw Exception(orderBody['error']?.toString() ?? 'Order could not be created.');
      }
      final orderId = orderBody['order_id']?.toString() ?? '';
      if (orderId.isEmpty) {
        throw Exception('Order service returned no order ID. Retry with the same request; do not place another order.');
      }
      await prefs.remove(pendingKeyName);
      _refresh();
      if (result['payment'] == 'cod') {
        if(mounted)setState(()=>_checkoutDone=true);
        await _autoBookDelivery(orderId.toString());
        _refresh();
        _openPurchasedProduct();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Order Placed Successfully!')));
      } else {
        if(mounted)setState(()=>_paymentPending=true);
        await _startRazorpayPayment(orderId.toString(), addressData['phone'].toString());
      }
    } catch (error) {
      if(mounted)setState(()=>_paymentPending=false);
      if (preparingSummary && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        preparingSummary = false;
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Checkout Failed: $error')));
    } finally {
      for (final controller in [label, name, phone, line1, line2, landmark, city, district, state, pin]) {
        controller.dispose();
      }
    }
  }
  Future<void> _retryRazorpayPayment() async {
    if (_paymentPending || !_canRetryRazorpayPayment) return;
    // Lock synchronously on the first retry tap, before any async preference read.
    if (mounted) setState(() {_paymentPending=true;_canRetryRazorpayPayment=false;});
    final prefs = await SharedPreferences.getInstance();
    final orderId = _activeRazorpayOrderId ?? prefs.getString('workly_pending_razorpay_order');
    final phone = prefs.getString('workly_pending_razorpay_phone') ?? '';
    if (orderId == null || orderId.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Payment Order Reference Is Missing. Do Not Create Another Payment.')));
      return;
    }
    await _startRazorpayPayment(orderId, phone);
  }

  Future<void> _startRazorpayPayment(String orderId, String phone) async {
    final user = Supabase.instance.client.auth.currentUser;
    final session = Supabase.instance.client.auth.currentSession;
    if (user == null || session == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign In Again Before Payment.')));
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final paymentKeyName = 'workly_razorpay_key_${orderId}';
    final paymentKey = prefs.getString(paymentKeyName) ?? _newCheckoutIdempotencyKey();
    await prefs.setString(paymentKeyName, paymentKey);
    await prefs.setString('workly_pending_razorpay_order', orderId);
    await prefs.setString('workly_pending_razorpay_key', paymentKey);
    await prefs.setString('workly_pending_razorpay_phone', phone);
    _activeRazorpayOrderId = orderId;
    _activeRazorpayPaymentKey = paymentKey;
    if (mounted) setState(() {_paymentPending=true;_canRetryRazorpayPayment=false;});

    try {
      final response = await http.post(
        Uri.parse('$supabaseUrl/functions/v1/razorpay-payments/create-order'),
        headers: {
          'Authorization': 'Bearer ${session.accessToken}',
          'apikey': supabasePublishableKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'order_id': orderId, 'idempotency_key': paymentKey}),
      );
      final decoded = jsonDecode(response.body);
      final payload = decoded is Map ? Map<String, dynamic>.from(decoded) : <String,dynamic>{};
      if (response.statusCode == 202 || payload['checking'] == true) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(payload['message']?.toString() ?? 'Payment status is being checked. Do not pay again.'),
        ));
        await _checkRazorpayPaymentStatus();
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode >= 500 || response.statusCode == 409) {
          await _checkRazorpayPaymentStatus();
        } else if (mounted) {
          setState(() => _paymentPending=false);
        }
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(payload['error']?.toString() ?? 'Could Not Start Online Payment.'),
        ));
        return;
      }
      final key = payload['key_id']?.toString() ?? '';
      final gatewayOrderId = payload['razorpay_order_id']?.toString() ?? '';
      final amount = (payload['amount'] as num?)?.toInt() ?? 0;
      if (key.isEmpty || gatewayOrderId.isEmpty || amount <= 0) {
        await _checkRazorpayPaymentStatus();
        return;
      }
      try {
        _razorpay.open({
          'key': key,
          'amount': amount,
          'currency': payload['currency'] ?? 'INR',
          'order_id': gatewayOrderId,
          'name': 'Workly Mart',
          'description': 'Workly Mart Order Payment',
          'prefill': {'contact': phone, 'email': user.email ?? ''},
          'notes': {'workly_order_id': orderId},
          'theme': {'color': '#176B3A'},
        });
      } catch (_) {
        await _checkRazorpayPaymentStatus();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Checkout Could Not Open. Payment Status Is Being Checked; Do Not Pay Again.'),
        ));
      }
    } catch (_) {
      // A network timeout is ambiguous: the server may already have created the
      // Razorpay order. Keep the same UUID and reconcile before allowing retry.
      await _checkRazorpayPaymentStatus();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Network Response Was Lost. Payment Is Being Checked; Do Not Pay Again.'),
      ));
    }
  }
  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return Scaffold(appBar: AppBar(title: const Text('My Cart')),
        body: const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Sign in to use your cart', subtitle: 'Your selected farm products will appear here.'));
    }
    return Scaffold(appBar: AppBar(title: const Text('My Cart')),
      body: FutureBuilder<List<Map<String, dynamic>>>(future: cartFuture, builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const _CartLoadingSkeleton();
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
            controller:widget.scrollController,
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
                      _AnimatedNumberText(value:q.toString(),style:const TextStyle(fontWeight:FontWeight.w800,fontFeatures:[FontFeature.tabularFigures()])),
                      IconButton(visualDensity:VisualDensity.compact,onPressed:()=>_changeQuantity(row['id'].toString(),q+1),
                        icon:const Icon(Icons.add_circle_outline)),
                    ]),
                  ])),
                ])));
            },
          )),
          SafeArea(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Subtotal'), _AnimatedNumberText(value:'₹${total.toStringAsFixed(2)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900,fontFeatures:[FontFeature.tabularFigures()])),
            ])),
            FilledButton(
              onPressed:_checkoutBusy||_paymentPending||_checkoutDone?null:_canRetryRazorpayPayment? _retryRazorpayPayment : _checkout,
              child:_checkoutBusy
                ?const SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2))
                :_paymentPending
                  ?const Text('Checking Payment — Do Not Pay Again')
                  :_checkoutDone
                    ?const Icon(Icons.check_rounded)
                    :_canRetryRazorpayPayment
                      ?const Text('Retry Payment')
                      :const Text('Checkout'),
            ),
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
            ? const Center(child: Icon(Icons.inventory_2_outlined, size: 58))
            : Image.network(product.imageUrl!, fit: BoxFit.cover, width: double.infinity,
                errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.inventory_2_outlined, size: 58))),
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

Future<void> _retryCancellationRefund(BuildContext context, String cancellationRequestId, Future<void> Function() refresh) async {
  try {
    final response = await Supabase.instance.client.functions.invoke('razorpay-payments', body: {
      'action': 'create-refund',
      'cancellation_request_id': cancellationRequestId,
    });
    if (response.status < 200 || response.status >= 300) {
      final details = response.data is Map ? (response.data as Map)['error']?.toString() : null;
      throw Exception(details ?? 'Razorpay Refund Could Not Be Started.');
    }
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Refund Status Updated. Failed Refunds Are Retried Safely; Completed Refunds Are Not Repeated.')),
    );
    await refresh();
  } catch (error) {
    if (context.mounted) {
      await refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Refund Retry: $error')),
      );
    }
  }
}

Future<void> _retryFailedRefundTransaction(BuildContext context, Map<String,dynamic> refund, Future<void> Function() refresh) async {
  try {
    final body = <String,dynamic>{'action':'create-refund'};
    final returnId = refund['return_request_id']?.toString();
    final orderRefundId = refund['order_refund_request_id']?.toString();
    final cancellationId = refund['cancellation_request_id']?.toString();
    if (returnId != null && returnId.isNotEmpty) {
      final productAmount = (refund['product_amount'] as num?)?.toDouble();
      if (productAmount == null || productAmount <= 0) throw Exception('Saved product refund calculation is missing; safe retry is blocked.');
      final returnRow = await Supabase.instance.client.from('return_requests')
          .select('return_type').eq('id', returnId).single();
      final returnType = returnRow['return_type']?.toString();
      if (returnType != 'customer_changed_mind' && returnType != 'seller_fault') {
        throw Exception('Saved return type is missing; safe retry is blocked.');
      }
      body.addAll({'return_request_id':returnId,'amount':productAmount,'return_type':returnType});
    } else if (orderRefundId != null && orderRefundId.isNotEmpty) {
      body['order_refund_request_id'] = orderRefundId;
    } else if (cancellationId != null && cancellationId.isNotEmpty) {
      body['cancellation_request_id'] = cancellationId;
    } else {
      throw Exception('Refund request reference is missing; safe retry is blocked.');
    }
    final response = await Supabase.instance.client.functions.invoke('razorpay-payments',body:body);
    if (response.status < 200 || response.status >= 300) {
      final details = response.data is Map ? (response.data as Map)['error']?.toString() : null;
      throw Exception(details ?? 'Razorpay refund retry failed.');
    }
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('Refund Retry Submitted. Razorpay Confirmation Is Still Required.')),
    );
    await refresh();
  } catch (e) {
    await refresh();
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Retry: $e')));
  }
}

Future<void> _createReturnRequest(BuildContext context, String orderId) async {
  final reason = TextEditingController();
  final details = TextEditingController();
  String returnType = 'seller_fault';
  try {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('Request a return'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: returnType,
            decoration: const InputDecoration(labelText: 'Return Reason Type'),
            items: const [
              DropdownMenuItem(value: 'seller_fault', child: Text('Wrong, Damaged, Defective Or Seller Issue')),
              DropdownMenuItem(value: 'customer_changed_mind', child: Text('Changed Mind / No Longer Needed')),
            ],
            onChanged: (value) { unawaited(HapticFeedback.selectionClick()); setDialogState(() => returnType = value ?? 'seller_fault'); },
          ),
          const SizedBox(height: 12),
          TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason')),
          TextField(controller: details, decoration: const InputDecoration(labelText: 'Details (Optional)'), maxLines: 3),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit Request')),
        ],
      ),
    ));
    if (confirmed != true) return;
    if (reason.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter A Return Reason.')));
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    await Supabase.instance.client.from('return_requests').insert({
      'order_id': orderId, 'customer_id': user.id,
      'return_type': returnType,
      'reason': reason.text.trim(), 'description': details.text.trim(),
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Return Request Submitted.')));
  } catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Return Request Failed: $e')));
  } finally {
    reason.dispose();
    details.dispose();
  }
}

Future<void> _submitCodRefundDetails(BuildContext context,String orderId) async {
 final holder=TextEditingController(),bank=TextEditingController(),account=TextEditingController(),ifsc=TextEditingController(),upi=TextEditingController();
 try{
  final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
   title:const Text('COD Refund Details'),
   content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    const Text('Enter Your UPI ID Or Bank Account Details. Refund Will Be Processed After Return And COD Settlement Verification.'),
    TextField(controller:upi,decoration:const InputDecoration(labelText:'UPI ID (Optional)')),
    const Divider(),
    TextField(controller:holder,decoration:const InputDecoration(labelText:'Account Holder Name')),
    TextField(controller:bank,decoration:const InputDecoration(labelText:'Bank Name')),
    TextField(controller:account,decoration:const InputDecoration(labelText:'Account Number'),keyboardType:TextInputType.number),
    TextField(controller:ifsc,decoration:const InputDecoration(labelText:'IFSC Code'),textCapitalization:TextCapitalization.characters),
   ])),
   actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Submit'))],
  ));
  if(ok!=true)return;
  final db=Supabase.instance.client;
  final result=await db.rpc('submit_cod_refund_payout_details',params:{
   'p_order_id':orderId,'p_account_holder':holder.text.trim(),'p_bank_name':bank.text.trim(),
   'p_account_number':account.text.trim(),'p_ifsc_code':ifsc.text.trim().toUpperCase(),'p_upi_id':upi.text.trim(),
  });
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('COD Refund Details Submitted. Reference: ${result.toString().substring(0,8)}')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('COD Refund Submission Failed: $e')));}
 finally{holder.dispose();bank.dispose();account.dispose();ifsc.dispose();upi.dispose();}
}

Widget _orderSheetLine(BuildContext context,String label,String value,{bool bold=false})=>Padding(padding:const EdgeInsets.only(bottom:10),child:Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Expanded(child:Text(label,style:TextStyle(fontWeight:bold?FontWeight.w800:FontWeight.w500))),const SizedBox(width:12),Text(value,style:TextStyle(fontWeight:bold?FontWeight.w900:FontWeight.w600,fontSize:bold?16:14))]));

Future<String?> _showOrderActionSheet(BuildContext context,{required String title,required String actionLabel,required double productPrice,required double deliveryCharge,required double refundCharge,required double refundAmount,required bool isRefund}) async {
 final reason=TextEditingController();
 try {
  return await showModalBottomSheet<String>(context:context,isScrollControlled:true,useSafeArea:true,barrierColor:Colors.transparent,backgroundColor:Theme.of(context).colorScheme.surface,shape:const RoundedRectangleBorder(borderRadius:BorderRadius.vertical(top:Radius.circular(24))),builder:(ctx)=>DraggableScrollableSheet(expand:false,initialChildSize:0.72,minChildSize:0.48,maxChildSize:0.94,builder:(ctx,scroll)=>SingleChildScrollView(controller:scroll,padding:EdgeInsets.fromLTRB(20,12,20,20+MediaQuery.of(ctx).viewInsets.bottom),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  Center(child:Container(width:42,height:4,decoration:BoxDecoration(color:Theme.of(ctx).dividerColor,borderRadius:BorderRadius.circular(8)))),
  const SizedBox(height:18),Text(title,style:Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.w900)),
  const SizedBox(height:8),Text(isRefund?'Refund charges use the actual reverse courier charge and Admin Shared Cost percentages. Final refund is confirmed after courier pickup.':'Review the cancellation amount before confirming.'),
  const SizedBox(height:18),
  _orderSheetLine(ctx,'Product Price','₹${productPrice.toStringAsFixed(2)}'),
  _orderSheetLine(ctx,'Original Delivery Charge Paid','₹${deliveryCharge.toStringAsFixed(2)}'),
  if(isRefund)_orderSheetLine(ctx,'Refund Charges','Calculated After Reverse Pickup'),
  const Divider(height:24),
  _orderSheetLine(ctx,isRefund?'Final Refund Amount':'Total Refund Amount',isRefund?'Confirmed After Reverse Pickup':'₹${refundAmount.toStringAsFixed(2)}',bold:true),
  const SizedBox(height:16),
  TextField(controller:reason,minLines:2,maxLines:4,decoration:InputDecoration(labelText:isRefund?'Refund Reason':'Cancellation Reason',hintText:'Enter the reason',border:const OutlineInputBorder())),
  const SizedBox(height:18),
  Row(children:[Expanded(child:OutlinedButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel'))),const SizedBox(width:12),Expanded(child:HoldToConfirmButton(label:actionLabel,onConfirm:() async {Navigator.pop(ctx,reason.text.trim());}))]),
  const SizedBox(height:8),const Text('Swipe down to close this sheet.',style:TextStyle(fontSize:12)),
 ]))));
 } finally {reason.dispose();}
}

Future<void> _createOrderRefundRequest(BuildContext context,Map<String,dynamic> order) async {
 // Product price is fixed from the paid order total. Reverse courier cost is
 // not known until pickup is booked/confirmed, so do not show a fabricated fee.
 final deliveryCharge=((order['delivery_fee'] as num?)??0).toDouble();
 final paidTotal=((order['total_amount'] as num?)??(((order['subtotal'] as num?)??0)+(order['delivery_fee'] as num? ?? 0))).toDouble();
 final productPrice=(paidTotal-deliveryCharge).clamp(0,double.infinity).toDouble();
 const refundCharge=0.0;
 final refundAmount=productPrice;
 final reason=await _showOrderActionSheet(context,title:'Confirm Refund Request',actionLabel:'Confirm Refund',productPrice:productPrice,deliveryCharge:deliveryCharge,refundCharge:refundCharge,refundAmount:refundAmount,isRefund:true);
 if(reason==null)return;
 try{
  if(reason.length<5)throw Exception('Enter a refund reason with at least 5 characters.');
  await Supabase.instance.client.rpc('request_order_refund',params:{'p_order_id':order['id'].toString(),'p_reason':reason});
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Refund Request Submitted. Refund Processing Starts After Reverse Courier Pickup Is Confirmed.')));
 }catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Request Failed: $e')));}
}

class _OrdersPage extends StatefulWidget {
  const _OrdersPage();

  @override
  State<_OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<_OrdersPage> {
  late Future<List<Map<String, dynamic>>> ordersFuture;
  String selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    ordersFuture = _loadOrders();
  }

  Future<List<Map<String, dynamic>>> _loadOrders() async {
    if (!supabaseConfigured) return <Map<String, dynamic>>[];
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) {
      throw StateError('Your Sign-In Session Has Expired. Please Sign In Again.');
    }

    Future<List<Map<String, dynamic>>> fetch() async {
      final result = await client.from('orders').select(
        'id,status,subtotal,delivery_fee,total_amount,created_at,payment_status,payment_method,delivery_address,'
        'order_items(id,product_id,seller_id,quantity,unit_price,products(id,name,unit,image_paths,hsn_code,gst_rate,gst_price_inclusive),seller_profiles:seller_profiles_public(store_name)),'
        'seller_order_fulfillments(status,seller_profiles:seller_profiles_public(store_name)),'
        'delivery_assignments(id,status,proof_note,delivery_partner_profiles(full_name,phone)),'
        'return_requests(id,status),cod_refund_payouts(id,status,amount,utr_reference,created_at),order_refund_requests(id,status,requested_amount,created_at),customer_order_cancellation_requests(id,status),shiprocket_shipments(id,awb_code,courier_name,tracking_url,current_status,etd,delivered_at),shiprocket_returns(id,seller_id,awb_code,courier_name,status,current_status,tracking_url,return_reason)'
      ).order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(result);
    }

    try {
      return await fetch();
    } on PostgrestException catch (error) {
      // A persisted user can occasionally retain an expired/stale access token.
      // Refresh once before surfacing an authorization failure to the UI.
      if (error.code == '42501' || error.code == '401' || error.code == 'PGRST301') {
        try {
          final refreshed = await client.auth.refreshSession();
          if (refreshed.session != null) return await fetch();
        } catch (_) {
          // The original, actionable error is shown below.
        }
      }
      rethrow;
    }
  }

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
      future: ordersFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.cloud_off_outlined, size: 58, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 18),
              const Text('Orders Unavailable', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(
                snapshot.error is StateError
                    ? snapshot.error.toString().replaceFirst('Bad state: ', '')
                    : 'We Could Not Load Your Orders. Check Your Connection And Try Again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => setState(() => ordersFuture = _loadOrders()),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ]),
          ));
        }
        final rows = snapshot.data ?? [];
        bool isRefund(Map<String, dynamic> row) {
          final payment = (row['payment_status'] ?? '').toString().toLowerCase();
          final returns = row['return_requests'] is List ? row['return_requests'] as List : const [];
          final refundRequests = row['order_refund_requests'] is List ? row['order_refund_requests'] as List : const [];
          return payment == 'refunded' ||
              returns.any((v) => v is Map && ['requested','approved','received','processing','processed','refunded','completed'].contains((v['status'] ?? '').toString().toLowerCase())) ||
              refundRequests.any((v) => v is Map && !['rejected','cancelled','failed'].contains((v['status'] ?? '').toString().toLowerCase()));
        }
        bool isCancelled(Map<String, dynamic> row) => (row['status'] ?? '').toString().toLowerCase() == 'cancelled';
        bool isFailed(Map<String, dynamic> row) {
          final payment = (row['payment_status'] ?? '').toString().toLowerCase();
          final status = (row['status'] ?? '').toString().toLowerCase();
          return ['failed','failure'].contains(payment) || ['failed','payment_failed'].contains(status);
        }
        final filteredRows = rows.where((row) {
          if (selectedFilter == 'Refund') return isRefund(row);
          if (selectedFilter == 'Cancel') return isCancelled(row);
          if (selectedFilter == 'Failed') return isFailed(row);
          return true;
        }).toList();
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final label in ['All','Refund','Cancel','Failed'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('$label (${rows.where((row) {                        if (label == 'Refund') return isRefund(row);
                        if (label == 'Cancel') return isCancelled(row);
                        if (label == 'Failed') return isFailed(row);
                        return true;
                      }).length})'),
                      selected: selectedFilter == label,
                      onSelected: (_) => setState(() => selectedFilter = label),
                    ),
                  ),
              ]),
            ),
          ),
          Expanded(child: filteredRows.isEmpty
            ? Center(child: Text(selectedFilter == 'All' ? 'No Orders Yet' : 'No ${selectedFilter} Orders'))
            : ListView.separated(
          padding: const EdgeInsets.all(14), itemCount: filteredRows.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final row = filteredRows[index];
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
              onTap: () async {
                await Navigator.push<void>(context, MaterialPageRoute<void>(builder: (_) => _OrderDetailsPage(order: row)));
                if (mounted) setState(() => ordersFuture = _loadOrders());
              },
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
        )),
        ]);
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
class _OrderDetailsPage extends StatefulWidget {
  const _OrderDetailsPage({required this.order});
  final Map<String,dynamic> order;

  @override
  State<_OrderDetailsPage> createState() => _OrderDetailsPageState();
}

class _OrderDetailsPageState extends State<_OrderDetailsPage> {
  late Map<String, dynamic> order;
  bool cancellationBusy = false;
  bool financialDetailsLoading = true;
  List<Map<String, dynamic>> paymentTransactions = [];
  List<Map<String, dynamic>> refundTransactions = [];
  List<Map<String, dynamic>> cancellationRecords = [];

  @override
  void initState() {
    super.initState();
    order = Map<String, dynamic>.from(widget.order);
    _loadFinancialDetails();
  }

  Future<void> _loadFinancialDetails() async {
    final db = Supabase.instance.client;
    final orderId = order['id']?.toString();
    if (orderId == null || orderId.isEmpty) {
      if (mounted) setState(() => financialDetailsLoading = false);
      return;
    }
    try {
      final results = await Future.wait([
        db.from('payment_transactions')
            .select('id,provider,provider_order_id,provider_payment_id,amount,currency,status,created_at,captured_at')
            .eq('order_id', orderId).order('created_at', ascending: false),
        db.from('refund_transactions')
            .select('id,provider,provider_refund_id,amount,status,failure_message,return_request_id,order_refund_request_id,cancellation_request_id,product_amount,created_at,updated_at')
            .eq('order_id', orderId).order('created_at', ascending: false),
        db.from('customer_order_cancellation_requests')
            .select('id,reason,status,admin_note,created_at,reviewed_at')
            .eq('order_id', orderId).order('created_at', ascending: false),
      ]);
      if (!mounted) return;
      setState(() {
        paymentTransactions = List<Map<String, dynamic>>.from(results[0] as List);
        refundTransactions = List<Map<String, dynamic>>.from(results[1] as List);
        cancellationRecords = List<Map<String, dynamic>>.from(results[2] as List);
        financialDetailsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => financialDetailsLoading = false);
    }
  }

  Future<void> _generateSellerInvoices() async {
    final allItems = order['order_items'] is List ? order['order_items'] as List : [];
    final sellerIds = allItems.whereType<Map>()
        .map((item) => item['seller_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty).toSet().toList();
    if (sellerIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Seller Invoice Details Are Not Available For This Order.')),
      );
      return;
    }
    try {
      final user = Supabase.instance.client.auth.currentUser;
      final customer = order['customer'] is Map
          ? Map<String, dynamic>.from(order['customer'] as Map)
          : <String, dynamic>{};
      if ((customer['email'] ?? '').toString().trim().isEmpty && user?.email != null) {
        customer['email'] = user!.email;
      }
      final invoiceOrder = Map<String, dynamic>.from(order);
      invoiceOrder['customer'] = customer;
      for (final sellerId in sellerIds) {
        final sellerRows = await Supabase.instance.client.rpc(
          'get_order_seller_invoice_profile',
          params: {'p_order_id': order['id'], 'p_seller_id': sellerId},
        );
        if (sellerRows is! List || sellerRows.isEmpty) {
          throw Exception('Seller Invoice Details Are Not Available For This Order.');
        }
        final seller = Map<String, dynamic>.from(sellerRows.first as Map);
        final sellerItems = allItems.whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .where((item) => item['seller_id']?.toString() == sellerId).toList();
        await printSellerInvoice(
          seller: Map<String, dynamic>.from(seller),
          order: invoiceOrder,
          items: sellerItems,
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Seller Invoice Could Not Be Generated: $error')),
      );
    }
  }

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
    List<dynamic> safeList(dynamic value) => value is List ? value : value is Map ? [value] : <dynamic>[];
    final sellers=safeList(order['seller_order_fulfillments']);
    final shipments=safeList(order['shiprocket_shipments']);
    final assignments=safeList(order['delivery_assignments']);
    final returns=safeList(order['return_requests']);
    final cancellations=cancellationRecords.isNotEmpty ? cancellationRecords : safeList(order['customer_order_cancellation_requests']);
    final refundRequests=safeList(order['order_refund_requests']);
    final codPayouts=safeList(order['cod_refund_payouts']);
    final shiprocketReturns=safeList(order['shiprocket_returns']);
    final parcelHandedOver=shipments.any((raw){
      if(raw is! Map)return false;
      final status=(raw['current_status']??'').toString().toLowerCase().replaceAll('_',' ').replaceAll('-',' ');
      return status.contains('picked up')||status.contains('out for pickup')||status.contains('in transit')||status.contains('out for delivery')||status.contains('delivered')
          || ['picked_up','completed'].contains((raw['pickup_status']??'').toString().toLowerCase());
    });
    final returnSellers=<String, String>{};
    for(final raw in items) { if(raw is Map && raw['seller_id']!=null) { final seller=raw['seller_profiles'] is Map ? raw['seller_profiles'] as Map : <String,dynamic>{}; returnSellers[raw['seller_id'].toString()]=(seller['store_name']??'Seller').toString(); } }
    final deliveryTimes=shipments.map((s)=>s is Map?DateTime.tryParse(s['delivered_at']?.toString()??''):null).whereType<DateTime>().toList();
    final latestDelivery=deliveryTimes.isEmpty?null:deliveryTimes.reduce((a,b)=>a.isAfter(b)?a:b);
    final refundWindowOpen=latestDelivery!=null&&DateTime.now().isBefore(latestDelivery.add(const Duration(hours:24)));
    final total=(order['subtotal'] as num?)?.toDouble()??0;
    String addressText(dynamic value) => (value ?? '').toString().trim();
    final addressParts=[address['address_line1'],address['address_line2'],address['landmark']].map(addressText).where((v)=>v.isNotEmpty).toList();
    final addressLine=addressParts.isNotEmpty?addressParts.join(', '):addressText(address['address']);
    final cityParts=<String>[];
    for(final value in [address['city'],address['district'],address['state'],address['pincode']]) {
      final part=addressText(value);
      if(part.isNotEmpty && !cityParts.any((existing)=>existing.toLowerCase()==part.toLowerCase())) cityParts.add(part);
    }
    final cityLine=cityParts.join(', ');
    return Scaffold(appBar:AppBar(title:const Text('Order Details')),body:ListView(padding:const EdgeInsets.fromLTRB(14,12,14,28),children:[
      _section(context,'Order Summary',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Order #${(order['id']?.toString() ?? '').length >= 8 ? order['id'].toString().substring(0,8) : order['id']?.toString() ?? 'Not Available'}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:18)),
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
        _line(context,'Name',addressText(address['recipient_name']??address['name'])),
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
        for(final raw in assignments) if(raw is Map) Builder(builder:(context){
          final partner=raw['delivery_partner_profiles'] is Map ? raw['delivery_partner_profiles'] as Map : <String,dynamic>{};
          return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            _line(context,'Delivery Partner',(partner['full_name']??'Not Assigned').toString()),
            _line(context,'Partner Status',_title(raw['status'])),
            if(raw['proof_note']!=null)_line(context,'Delivery Note',raw['proof_note'].toString()),
          ]);
        }),
      ])),
      _section(context,'Seller Updates',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(sellers.isEmpty)const Text('Seller Has Not Updated This Order Yet.'),
        for(final raw in sellers) if(raw is Map) Builder(builder:(context){
          final seller=raw['seller_profiles'] is Map ? raw['seller_profiles'] as Map : <String,dynamic>{};
          return Padding(padding:const EdgeInsets.only(bottom:14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text((seller['store_name']??'Seller').toString(),style:const TextStyle(fontWeight:FontWeight.w700)),
            const SizedBox(height:4),
            Text(_title(raw['status']),style:TextStyle(color:Theme.of(context).colorScheme.onSurfaceVariant,fontWeight:FontWeight.w600)),
          ]));
        }),
      ])),
      _section(context,'Payment Details',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _line(context,'Payment Method',_title(order['payment_method'])),
        _line(context,'Payment Status',_title(order['payment_status'])),
        if(paymentTransactions.isEmpty && financialDetailsLoading)
          const Text('Loading Payment Transaction Details...'),
        for(final payment in paymentTransactions)...[
          _line(context,'Payment Provider',_title(payment['provider'])),
          _line(context,'Transaction Status',_title(payment['status'])),
          _line(context,'Paid Amount','₹${((payment['amount'] as num?) ?? 0).toStringAsFixed(2)} ${payment['currency'] ?? 'INR'}'),
          if(payment['provider_payment_id']!=null)
            _line(context,'Payment Reference',payment['provider_payment_id'].toString()),
        ],
        if(refundTransactions.isNotEmpty)...[
          const Divider(),
          const Text('Refund Transactions',style:TextStyle(fontWeight:FontWeight.w800)),
          for(final refund in refundTransactions)...[
            _line(context,'Refund Status',_title(refund['status'])),
            _line(context,'Refund Amount','₹${((refund['amount'] as num?) ?? 0).toStringAsFixed(2)}'),
            _line(context,'Refund Provider',_title(refund['provider'])),
            if(refund['provider_refund_id']!=null)
              _line(context,'Refund Reference',refund['provider_refund_id'].toString()),
            if(refund['failure_message']!=null && refund['failure_message'].toString().isNotEmpty)
              _line(context,'Refund Note',refund['failure_message'].toString()),
            if(refund['status']?.toString().toLowerCase()=='failed')
              SizedBox(width:double.infinity,child:OutlinedButton.icon(
                onPressed:financialDetailsLoading?null:()=>_retryFailedRefundTransaction(context,Map<String,dynamic>.from(refund),_loadFinancialDetails),
                icon:const Icon(Icons.refresh),label:const Text('Retry Razorpay Refund'),
              )),
          ],
        ] else if(order['status']=='cancelled' && order['payment_method']?.toString().toLowerCase()=='razorpay' && order['payment_status']?.toString().toLowerCase()!='refunded' && !financialDetailsLoading)
          const Text('Refund Transaction Is Not Recorded Yet. Please Check Again Or Contact Workly Mart Support.'),
        if(financialDetailsLoading)
          const Padding(padding:EdgeInsets.only(top:8),child:LinearProgressIndicator()),
      ])),
      _section(context,'Price Details',Column(children:[
        _line(context,'Items Subtotal','₹${total.toStringAsFixed(2)}'),
        _line(context,'Delivery Charge',((order['delivery_fee'] as num?)??0)<=0?'FREE':'₹${((order['delivery_fee'] as num?)??0).toStringAsFixed(2)}'),const Divider(),
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[const Text('Total Amount',style:TextStyle(fontWeight:FontWeight.w900,fontSize:15)),Text('₹${((order['total_amount'] as num?)??total).toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.w900,fontSize:17))]),
      ])),
      SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:_generateSellerInvoices,icon:const Icon(Icons.picture_as_pdf_outlined),label:const Text('View / Save Seller Invoice PDF'))),
      if(refundRequests.isNotEmpty)_section(context,'Refund Request',Column(children:[for(final raw in refundRequests)if(raw is Map)_line(context,'Refund Status',_title(raw['status']))])),
      if(order['status']=='delivered'&&(refundWindowOpen||shiprocketReturns.isNotEmpty))_section(context,'Refund & Reverse Pickup',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Choose A Reason And Courier. Admin Shared Cost Determines Customer, Seller And Workly Mart Shares. Razorpay Refund Starts Only After Courier Pickup Is Confirmed.'),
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
            if(!refundWindowOpen)return const Padding(padding:EdgeInsets.only(top:8),child:Text('24-Hour Refund Window Has Expired. New Reverse Pickup Is Unavailable.'));
            return ShiprocketReversePickupButton(orderId:order['id'].toString(),sellerId:entry.key,sellerName:entry.value);
          }),
        ],
      ])),
      if(returns.isNotEmpty)_section(context,'Return / Refund',Column(children:[
        for(final raw in returns)if(raw is Map)_line(context,'Return Status',_title(raw['status'])),
      ])),
      if(order['status']=='delivered'&&!refundWindowOpen&&shiprocketReturns.isEmpty&&returns.isEmpty)_section(context,'Refund Window',const Text('The 24-Hour Refund Window Has Expired. New Refund Requests And Reverse Pickups Are Unavailable.')),
      if(order['payment_method']?.toString().toLowerCase()=='cod'&&shiprocketReturns.any((r)=>r is Map&&RegExp(r'picked up|picked-up|pickup completed|in transit|shipped|delivered',caseSensitive:false).hasMatch((r['current_status']??'').toString()))&&codPayouts.isEmpty)
        FilledButton.icon(onPressed:()=>_submitCodRefundDetails(context,order['id'].toString()),icon:const Icon(Icons.account_balance),label:const Text('Submit COD Refund Bank Details')),
      if(codPayouts.isNotEmpty)_section(context,'COD Refund Payout',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        for(final raw in codPayouts)if(raw is Map)...[
          _line(context,'Refund Status',_title(raw['status'])),
          _line(context,'Refund Amount','₹${((raw['amount'] as num?)??0).toStringAsFixed(2)}'),
          if(raw['utr_reference']!=null)_line(context,'UPI / Bank UTR',raw['utr_reference'].toString()),
        ],
      ])),
      if(order['payment_method']?.toString().toLowerCase()=='cod'&&shiprocketReturns.any((r)=>r is Map&&RegExp(r'picked up|picked-up|pickup completed|in transit|shipped|delivered',caseSensitive:false).hasMatch((r['current_status']??'').toString()))&&codPayouts.isEmpty)
        const Text('Bank Details Can Be Submitted After Shiprocket Confirms Return Pickup. Refund Payment Will Follow Return Receipt And COD Settlement Verification.'),
      if(refundRequests.isNotEmpty&&order['payment_method']?.toString().toLowerCase()=='razorpay')const Text('Your Automatic Refund Has Been Initiated To Your Original Razorpay Payment Method. Refund Completion Depends On Razorpay Processing.'),
      if(cancellations.isNotEmpty)_section(context,'Cancellation Details',Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        for(final raw in cancellations) if(raw is Map)...[
          _line(context,'Request Status',_title(raw['status'])),
          if(raw['reason']!=null)_line(context,'Reason',raw['reason'].toString()),
          if(raw['created_at']!=null)_line(context,'Requested On',_date(raw['created_at'])),
          if(raw['admin_note']!=null && raw['admin_note'].toString().isNotEmpty)
            _line(context,'Update',raw['admin_note'].toString()),
        ],
        if(order['status']=='cancelled'&&order['payment_method']?.toString().toLowerCase()=='razorpay'
            && ['paid','captured','completed','success','partially_refunded'].contains(order['payment_status']?.toString().toLowerCase())
            && cancellations.first is Map)
          SizedBox(width:double.infinity,child:FilledButton.icon(
            onPressed:financialDetailsLoading?null:()=>_retryCancellationRefund(context,(cancellations.first as Map)['id'].toString(),_loadFinancialDetails),
            icon:const Icon(Icons.refresh),label:const Text('Check / Retry Refund'),
          )),
      ])),
      if(order['status']=='cancelled' && cancellations.isEmpty)
        _section(context,'Cancellation Details',const Text('This Order Is Cancelled. Cancellation Request Details Are Not Available Yet.')),
      if(order['status']=='cancelled')
        const Card(child:Padding(padding:EdgeInsets.all(14),child:Row(children:[
          Icon(Icons.check_circle,color:Colors.green),
          SizedBox(width:10),
          Expanded(child:Text('This Order Has Been Cancelled. Payment And Refund Status Are Shown Above.')),
        ]))),
      if((order['status']=='pending'||order['status']=='confirmed')&&cancellations.isEmpty&&!parcelHandedOver)
        OutlinedButton.icon(
          onPressed: cancellationBusy ? null : () async {
            setState(() => cancellationBusy = true);
            final requestId = await _createCancellationRequest(context, order);
            if (!mounted) return;
            if (requestId != null) {
              final updated = List<dynamic>.from(order['customer_order_cancellation_requests'] is List
                  ? order['customer_order_cancellation_requests'] as List : <dynamic>[]);
              updated.add({'id': requestId, 'status': 'approved'});
              setState(() {
                order['status'] = 'cancelled';
                order['customer_order_cancellation_requests'] = updated;
                cancellationRecords = updated.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList();
                cancellationBusy = false;
              });
              await _loadFinancialDetails();
            } else {
              setState(() => cancellationBusy = false);
            }
          },
          icon: cancellationBusy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.cancel_outlined),
          label: Text(cancellationBusy ? 'Cancelling...' : 'Request Order Cancellation'),
        ),
      if(parcelHandedOver)const Padding(padding:EdgeInsets.only(top:8),child:Text('Cancellation Is No Longer Available Because The Parcel Has Been Handed Over To The Delivery Partner.',style:TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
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
    if(user==null)return Scaffold(appBar:AppBar(title:const Text('More')),body:SingleChildScrollView(child:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const CircleAvatar(radius:34,child:Icon(Icons.person_outline,size:36)),const SizedBox(height:12),
      const Text('Welcome to WORKLY MART',style:TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
      const SizedBox(height:8),const Text('Sign in to view your profile, orders and seller tools.',textAlign:TextAlign.center),
      const SizedBox(height:18),SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:onSignIn,icon:const Icon(Icons.login),label:const Text('Sign in / Register'))),
      const SizedBox(height:10),SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const LegalPoliciesPage())),icon:const Icon(Icons.policy_outlined),label:const Text('Legal & Policies'))),
      const SizedBox(height:8),SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const FaqPage())),icon:const Icon(Icons.quiz_outlined),label:const Text('Frequently Asked Questions'))),
      const SizedBox(height:8),SizedBox(width:double.infinity,child:OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SupportPage())),icon:const Icon(Icons.support_agent_outlined),label:const Text('Help & Support'))),
    ])))));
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
      _option(Icons.policy_outlined,'Legal & Policies',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const LegalPoliciesPage()))),
      _option(Icons.quiz_outlined,'Frequently Asked Questions',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const FaqPage()))),
      _option(Icons.support_agent_outlined,'Help & Support',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SupportPage()))),
      _option(Icons.storefront_outlined,'Sell on WORKLY MART',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const SellerPortalPage()))),
      if(isOwner)...[
        _option(Icons.admin_panel_settings_outlined,'Admin Moderation',()=>Navigator.push(context,MaterialPageRoute<void>(builder:(_)=>const FarmAdminPage()))),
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
          Positioned.fill(child:Container(width:double.infinity,color:Theme.of(context).colorScheme.surfaceContainerHighest,alignment:Alignment.center,child:p.imageUrl==null?const Icon(Icons.inventory_2_outlined,size:48):Image.network(p.imageUrl!,fit:BoxFit.cover,width:double.infinity,errorBuilder:(_,__,___)=>const Icon(Icons.inventory_2_outlined,size:48)))),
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
    const countryName = 'India';
    const countryCode = 'IN';
    const phoneCountryCode = '91';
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
                      const InputDecorator(
                        decoration: InputDecoration(labelText: 'Country', border: OutlineInputBorder()),
                        child: Text('India (+91)'),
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
                    final validPhone = RegExp(r'^[0-9]{10}$').hasMatch(phone.text.trim());
                    final validPin = RegExp(r'^[0-9]{6}$').hasMatch(pincode.text.trim());
                    if (name.text.trim().isEmpty || !validPhone || line1.text.trim().isEmpty ||
                        city.text.trim().isEmpty || state.text.trim().isEmpty || !validPin) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(content: Text('Please Enter A Valid 10-Digit Mobile Number And Complete Address With 6-Digit PIN.')),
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
    final accepted=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Delete Address?'),
      content:const Text('This Saved Address Will Be Deleted.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        SizedBox(width:190,child:HoldToConfirmButton(label:'Delete Address',onConfirm:() async {Navigator.pop(ctx,true);})),
      ],
    ));
    if(accepted!=true)return;
    final user = db.auth.currentUser!;
    try{
      await db.from('customer_addresses').delete().eq('id', row['id']).eq('user_id', user.id);
      await load();
    }catch(error){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Address Delete Failed: $error')));
    }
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


Future<String?> _createCancellationRequest(BuildContext context, Map<String,dynamic> order) async {
 final deliveryCharge=((order['delivery_fee'] as num?)??0).toDouble();
 final total=(order['total_amount'] as num?)?.toDouble()??(((order['subtotal'] as num?)??0).toDouble()+deliveryCharge);
 final productPrice=(total-deliveryCharge).clamp(0,double.infinity).toDouble();
 final reason=await _showOrderActionSheet(context,title:'Confirm Order Cancellation',actionLabel:'Confirm Cancellation',productPrice:productPrice,deliveryCharge:deliveryCharge,refundCharge:0,refundAmount:total,isRefund:false);
 if(reason==null)return null;
 String? createdRequestId;
 try {
  if(reason.isEmpty)throw Exception('Enter a cancellation reason.');
  if(Supabase.instance.client.auth.currentUser==null)throw Exception('Sign In Required.');
  final shiprocketCancel=await Supabase.instance.client.functions.invoke('shiprocket-api',body:{
   'action':'cancel_order','order_id':order['id'].toString(),
  });
  if(shiprocketCancel.status<200||shiprocketCancel.status>=300){
   final details=shiprocketCancel.data is Map?(shiprocketCancel.data as Map)['error']?.toString():null;
   throw Exception(details??'Delivery cancellation could not be confirmed. Order was not cancelled.');
  }
  final requestId=await Supabase.instance.client.rpc('request_customer_order_cancellation',params:{'p_order_id':order['id'].toString(),'p_reason':reason});
  createdRequestId=requestId.toString();
  final payment=await Supabase.instance.client.from('orders').select('payment_method,payment_status').eq('id',order['id'].toString()).single();
  final paid=payment['payment_method']?.toString().toLowerCase()=='razorpay'&&['paid','captured','completed','success'].contains(payment['payment_status']?.toString().toLowerCase());
  if(paid){final refund=await Supabase.instance.client.functions.invoke('razorpay-payments',body:{'action':'create-refund','cancellation_request_id':requestId.toString()});if(refund.status<200||refund.status>=300){final details=refund.data is Map?(refund.data as Map)['error']?.toString():null;throw Exception('Order Cancelled. Refund Retry Needed: ${details??'Contact Workly Support.'}');}}
  if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(paid?'Order Cancelled. Full Refund Initiated.':'Order Cancelled Successfully.')));
  return createdRequestId;
 } catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Cancellation: $e')));return createdRequestId;}
}

// Kept as a dedicated tracking screen for order-detail navigation.
// ignore: unused_element


