import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class HoldToConfirmButton extends StatefulWidget {
  const HoldToConfirmButton({required this.label,required this.onConfirm});
  final String label;
  final Future<void> Function() onConfirm;
  @override State<HoldToConfirmButton> createState()=>HoldToConfirmButtonState();
}
class HoldToConfirmButtonState extends State<HoldToConfirmButton> with SingleTickerProviderStateMixin {
  late final AnimationController _progress=AnimationController(vsync:this,duration:const Duration(seconds:1))
    ..addStatusListener((status){if(status==AnimationStatus.completed&&_holding)_execute();});
  bool _holding=false,_running=false,_completed=false;
  @override void dispose(){_progress.dispose();super.dispose();}
  void _start(){
    if(_running||_completed)return;
    setState(()=>_holding=true);
    _progress.forward(from:0);
  }
  void _cancel(){
    if(!_holding)return;
    setState(()=>_holding=false);
    if(_progress.status!=AnimationStatus.completed)_progress.reverse();
  }
  Future<void> _execute() async {
    if(_running||_completed)return;
    _holding=false;
    setState(()=>_running=true);
    try{
      await widget.onConfirm();
      if(mounted)setState(()=>_completed=true);
    }catch(error){
      if(mounted){
        setState(()=>_running=false);
        _progress.value=0;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Action Failed: $error')));
      }
    }
  }
  Future<void> _accessibleConfirm() async {
    if(_running||_completed)return;
    final accepted=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Confirm Action'),
      content:Text('Do You Want To Continue With: ${widget.label}?'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirm')),
      ],
    ));
    if(accepted==true&&mounted)await _execute();
  }
  @override Widget build(BuildContext context){
    final reduce=MediaQuery.of(context).disableAnimations;
    return Semantics(
      button:true,enabled:!_running&&!_completed,
      label:'Hold for one second to ${widget.label}. Activate for an accessible confirmation dialog.',
      onTap:_accessibleConfirm,
      child:Focus(
        onKeyEvent:(node,event){
          if(event is KeyDownEvent&&(event.logicalKey==LogicalKeyboardKey.enter||event.logicalKey==LogicalKeyboardKey.space)){
            _accessibleConfirm();return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child:GestureDetector(
          behavior:HitTestBehavior.opaque,
          onTapDown:(_)=>_start(),onTapUp:(_)=>_cancel(),onTapCancel:_cancel,
          child:AnimatedScale(
            scale:_holding&&!reduce?0.97:1,
            duration:Duration(milliseconds:reduce?80:100),
            child:AnimatedBuilder(
              animation:_progress,
              builder:(context,child)=>Stack(
                alignment:Alignment.centerLeft,
                children:[
                  SizedBox(width:double.infinity,height:52,child:DecoratedBox(
                    decoration:BoxDecoration(color:Theme.of(context).colorScheme.primary,borderRadius:BorderRadius.circular(14)),
                  )),
                  if(_holding)Positioned.fill(child:Align(alignment:Alignment.centerLeft,child:FractionallySizedBox(
                    widthFactor:_progress.value,child:DecoratedBox(decoration:BoxDecoration(color:Theme.of(context).colorScheme.onPrimary.withValues(alpha:0.22),borderRadius:BorderRadius.circular(14))),
                  ))),
                  SizedBox(width:double.infinity,height:52,child:Center(child:_running
                    ?SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2,color:Theme.of(context).colorScheme.onPrimary))
                    :_completed?Icon(Icons.check_rounded,color:Theme.of(context).colorScheme.onPrimary)
                    :Text(_holding?'Keep Holding…':'Hold 1 Second • ${widget.label}',style:TextStyle(color:Theme.of(context).colorScheme.onPrimary,fontWeight:FontWeight.w800)))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

