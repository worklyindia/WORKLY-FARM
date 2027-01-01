const groups = [
  { title: "Orders", items: [
    ["How Do I Place An Order?", "Choose A Product, Select The Required Quantity, Add It To Your Cart And Continue To Checkout. Confirm Your Delivery Address And Payment Method Before Placing The Order."],
    ["Where Can I See My Orders?", "Open More And Select My Orders. You Can View Order Details, Current Status And Available Actions There."],
    ["Can I Cancel My Order?", "You Can Cancel An Eligible Order Before The Delivery Partner Confirms Pickup / Handover. After Handover, The Cancellation Option Is Unavailable; Eligible Return Or Refund Rights Remain Available."]
  ]},
  { title: "Payments", items: [
    ["Which Payment Methods Are Available?", "Available Online Payment Methods And Cash On Delivery (COD) Are Shown At Checkout. Availability Depends On The Order, Delivery PIN Code, Seller Settings And Payment Provider."],
    ["How Does Cash On Delivery Work?", "If COD Is Available At Checkout, Pay The Delivery Amount When Your Order Is Delivered."],
    ["When Is My Online Payment Confirmed?", "An Online Order Is Confirmed After The Payment Provider Result Is Verified By Workly Mart."]
  ]},
  { title: "Delivery", items: [
    ["How Can I Track My Delivery?", "Open My Orders And Select The Relevant Order To View Available Delivery Updates. Tracking Events Depend On The Delivery Partner."],
    ["Why Is Delivery Not Available For My PIN Code?", "Delivery Depends On Seller Pickup Location, Destination PIN Code, Package Details And Delivery Partner Serviceability."]
  ]},
  { title: "Returns & Refunds", items: [
    ["How Do I Request A Return?", "Open The Delivered Order And Use The Return Option If It Is Available. Submit The Reason And Any Requested Evidence. Statutory Consumer Rights Are Not Restricted."],
    ["Where Will My Prepaid Refund Be Sent?", "An Approved Prepaid Refund Is Initiated To The Original Payment Source. Banks And Payment Providers May Need Additional Time To Reflect The Credit."],
    ["How Does A COD Refund Work?", "After Confirmed Return Pickup, Submit Bank Or UPI Details If Requested. Payout Is Processed After The Returned Parcel Is Received And COD Settlement Is Verified. Never Share OTP Or UPI PIN."]
  ]},
  { title: "Account & Sellers", items: [
    ["How Do I Update My Profile Or Address?", "Open More To Edit Your Profile Or Manage Saved Delivery Addresses."],
    ["How Can I Sell On Workly Mart?", "Open More And Select Sell On Workly Mart. Complete The Seller Application And Required Verification. Selling Starts Only After Required Approval."]
  ]},
  { title: "Support", items: [
    ["How Do I Contact Customer Support?", "Open More And Select Help & Support. Submit A Ticket And Follow Its Status And Replies On The Same Page."]
  ]}
];
export default function FaqPage(){
 return <main style={{maxWidth:900,margin:"0 auto",padding:"32px 20px"}}>
  <a href="/" style={{color:"inherit",textDecoration:"none"}}>← Back To Workly Mart Admin</a>
  <header style={{margin:"24px 0"}}><p style={{fontWeight:700,letterSpacing:1}}>WORKLY MART</p><h1 style={{fontSize:34,margin:"8px 0"}}>Frequently Asked Questions</h1><p style={{opacity:.75}}>Quick Answers About Orders, Payments, Delivery, Returns And Your Account.</p></header>
  {groups.map(group=><section key={group.title} style={{margin:"28px 0"}}><h2 style={{fontSize:21}}>{group.title}</h2>{group.items.map(([question,answer])=><details key={question} style={{borderBottom:"1px solid #8885",padding:"15px 0"}}><summary style={{cursor:"pointer",fontWeight:700}}>{question}</summary><p style={{lineHeight:1.65,opacity:.85}}>{answer}</p></details>)}</section>)}
 </main>;
}
