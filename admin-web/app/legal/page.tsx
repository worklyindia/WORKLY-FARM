import {createClient} from "@supabase/supabase-js";
const sections = [
  ["Terms Of Use", [
    "Workly Mart Is An India-Focused Marketplace Connecting Customers With Independent Sellers. Sellers Remain Responsible For Accurate Listings, Product Quality, Applicable Licences, Packaging, Invoices And Fulfilment. Nothing In These Terms Limits Rights That Cannot Be Excluded Under Indian Law.",
    "Customers Must Review Product Details, Total Price, Delivery Charges, Return Conditions And Any Applicable Product Declarations Before Confirming An Order. Consent Must Be Express And Affirmative."
  ]],
  ["Privacy Policy", [
    "Personal Information Such As Name, Phone, Email, Delivery Address, Order History, Support Messages And Security Logs Is Used To Operate Accounts, Orders, Payments, Delivery, Fraud Prevention And Legal Compliance.",
    "Relevant Order And Delivery Information May Be Shared With The Seller, Delivery Provider And Payment Provider To Complete The Requested Transaction. Workly Mart Does Not Intentionally Store Full Card Numbers, CVV Or UPI PINs. Payment Credentials Are Handled By The Payment Provider.",
    "The Published Privacy Notice Must Identify The Legal Data Fiduciary, Privacy Contact, Purposes And Categories Of Data, Retention Periods, Processors / Sharing, Security Safeguards, User Request And Grievance Process, And Applicable Consent Workflows. Do Not Launch With This Placeholder Unresolved.",
    "The DPDP Commencement Notification Dated 13 November 2025 Has A Phased Schedule: Certain Provisions Began On 13 November 2025, Specified Provisions Began After One Year, And The Main Personal-Data Processing, Notice, Consent, Rights And Security Duties are scheduled after eighteen months (13 May 2027). Implement Each Provision By Its Own Commencement Date."
  ]],
  ["Refund & Cancellation Policy", [
    "Order Cancellation Is Available Only While The Order Is Eligible And Before Confirmed Courier Handover. After Handover, Customers May Use The Eligible Return / Refund Process; Statutory Consumer Rights Are Not Restricted By A Platform Time Limit.",
    "Approved Prepaid Refunds Are Initiated To The Original Razorpay Payment Transaction / Payment Source. The Final Credit Time Depends On The Payment Provider And Issuer.",
    "For COD Orders, Customers May Submit Bank Or UPI Details After Confirmed Return Pickup. Payout Is Released Only After The Returned Parcel Is Received And COD Remittance Is Verified. A UTR / Transfer Reference Is Recorded. Never Share OTP Or UPI PIN To Receive A Refund.",
    "Seller Wallet Debits For Seller-Responsible Refunds And Actual Return Charges Are Internal Seller Settlements. They Do Not Reduce The Customer's Approved Refund Entitlement. No Unlawful Or Undisclosed Customer Cancellation / Refund Fee Is Imposed."
  ]],
  ["Return & Replacement Policy", [
    "Return Eligibility, Product Exceptions, Window And Any Customer-Payable Return Shipping Cost Must Be Disclosed On The Product Page Before Checkout.",
    "Damaged, Defective, Incorrect, Spurious Or Materially Misdescribed Products Must Be Reviewed For A Remedy Under Applicable Law. For Seller-Responsible Wrong / Damaged / Defective Returns, The Seller Bears Applicable Reverse Delivery Charges, Supported By The Actual Verifiable Invoice.",
    "Change-Of-Mind Returns Are Accepted Only Where The Listing Offers That Option And Any Return Cost Was Clearly Disclosed Before Purchase."
  ]],
  ["Shipping & Delivery Policy", [
    "Domestic India Delivery Only Is Enabled At Present. Delivery Availability, Estimated Date, Speed And Charges Depend On PIN Code, Distance, Package Weight / Dimensions, Courier Serviceability, COD And Taxes.",
    "Tracking And Delivery Events Are Displayed When Supplied By The Delivery Partner. A Delivered Scan Does Not Mean COD Remittance Has Already Reached The Merchant; COD Is Reconciled Against The Provider Settlement Cycle.",
    "Sellers Must Preserve Pickup Manifests, Package Photos And Delivery Proof. Damage, Tampering, Shortage, Fake Delivery And Loss Claims Must Be Raised Within The Applicable Carrier Claim Window."
  ]],
  ["Payments & COD Policy", [
    "Online Payments Are Processed By The Configured Payment Provider. An Order Is Prepaid Only After Server-Side Payment Verification. Payment Methods And All Mandatory Charges Must Be Shown Before Order Confirmation.",
    "COD Availability Depends On Delivery Serviceability, Seller Settings, Risk Checks And Provider Support. COD Customer Refunds Are Paid To Verified Bank / UPI Details Only After Return Receipt And COD Settlement Verification.",
    "Never Share Card PIN, CVV, OTP, Netbanking Password Or UPI PIN With Workly Mart Support."
  ]],
  ["Seller Terms & Marketplace Rules", [
    "Sellers Must Complete Required Identity, Business, Bank, Tax And Product Verification, And Enter Into The Required Marketplace Seller Agreement Before Selling.",
    "Sellers Must Display Their Business Name (Whether Registered Or Not), Geographic Address, Customer Care Number, Website Details And Email Where Available, Seller Rating Or Aggregated Feedback, And Other Required Seller Information. Applicable Government-Issued Identification Numbers, Including GSTIN Or MSME Registration Number, Must Be Collected And Displayed Where Required.",
    "Before Purchase, Sellers Must Disclose Country Of Origin, Best-Before / Use-By Date Where Applicable, Return / Refund / Exchange Terms, Warranty / Guarantee, Delivery And Shipping, Return Shipping Cost, Payment Modes, Grievance Process, Product Quantity And All Mandatory Charges. Sellers Must Honour Orders, Maintain Stock, Issue Required Invoices And Pack Safely."
  ]],
  ["Grievance Redressal", [
    "Customers Can Raise An In-App Support Complaint And Track It Using A Ticket Number. The Grievance Officer Must Acknowledge A Complaint Within 48 Hours, Provide The Complainant A Copy Of The Complaint As Recorded, And Redress It Within One Month. From 1 January 2027, The Marketplace Must Also Become A Partner In The National Consumer Helpline Convergence Process.",
    "National Consumer Helpline: 1915 And consumerhelpline.gov.in. The Marketplace Must Become A Partner In The National Consumer Helpline Convergence Process From 1 January 2027; Displaying This Contact Alone Does Not Mean Integration Is Already Active.",
    "The Business Must Publish A Real Grievance Officer Name, Designation, Email And Phone Before Public Launch."
  ]],
  ["Legal Business & Contact Information", [
    "Platform / Trade Name: Workly Mart.",
    "Legal Entity / Proprietor Name: Gohil Vishalbhai Muljibhai (Proprietorship).",
    "Principal / Registered Business Address: MUST BE ADDED AND VERIFIED BEFORE PUBLIC LAUNCH.",
    "Website Name And Details, Principal Address Of Headquarters And Every Branch, Customer Care Email, Landline And Mobile Numbers: MUST BE ADDED AND VERIFIED BEFORE PUBLIC LAUNCH.",
    "Grievance Officer Name, Designation, Business Email, Landline And Mobile Number: MUST BE ADDED AND VERIFIED BEFORE PUBLIC LAUNCH.",
    "GSTIN, PAN, FSSAI Licence / Registration And Other Registrations Must Be Displayed Only Where Applicable And Verified."
  ]],
  ["Product, Food Safety & Labelling", [
    "Sellers Must Obtain All Licences Applicable To Their Products And Business. Food Sellers Must Follow Applicable FSSAI, Food Labelling, Hygiene, Storage, Batch, Net Quantity And Best-Before / Use-By Requirements.",
    "Packaged Goods Must Carry Applicable Legal Metrology Declarations Including Manufacturer / Packer, Product Name, Net Quantity, MRP And Consumer Care Details. Product Origin And Importer Details Must Be Disclosed Where Required.",
    "Organic, Certified, Chemical-Free And Similar Claims Must Be Supported By Valid Evidence."
  ]],
  ["Prohibited & Restricted Products", [
    "Illegal, Counterfeit, Stolen, Hazardous, Restricted Or Courier-Prohibited Goods Must Not Be Listed. Regulated Food, Seeds, Fertilisers, Pesticides, Medicines, Alcohol And Other Controlled Categories Require Platform Approval And All Applicable Licences.",
    "A Product May Be Legal To Sell But Not Accepted By A Particular Courier Or Transport Mode. Sellers Must Check Carrier Acceptance Before Booking. Dangerous Chemicals, Insecticides, Fertilisers, Poisons, Flammable Liquids, Aerosols And Other Restricted Goods May Be Refused."
  ]],
  ["Advertising, Rankings & User Choices", [
    "Sponsored Listings And Paid Placements Must Be Clearly And Prominently Identified. Search Results Must Not Be Manipulated To Mislead Users In View Of Their Search Query. The Platform Must Publicly Explain, In Plain Language, Its Main Ranking Parameters In Descending Order Of Significance And Their Relative Importance.",
    "Where A Price Reduction Is Announced, Show The Reduced Price And The Lowest Price Charged During The 30 Days Before The Reduction Announcement. From 1 January 2027, The Seller Name Must Appear Clearly And Prominently On Each Invoice In The Same Font Size As The Marketplace Name.",
    "The Platform Must Avoid False Urgency, Basket Sneaking, Confirm Shaming, Forced Action, Hidden Charges, Drip Pricing And Misleading Consent. It Must Conduct A Yearly Dark-Pattern Self-Audit And Prominently Display Its Compliance Certificate."
  ]],
  ["Disclaimer", [
    "Workly Mart Is A Marketplace Platform And Does Not Manufacture Every Product Listed By Independent Sellers. Seller Product Claims And Obligations Remain With The Relevant Seller, Without Limiting Platform Liability Under Applicable Law.",
    "These Policies Are A Compliance-Oriented Draft, Not Legal Advice Or A Government / Provider Approval. Requirements Depend On The Actual Legal Entity, State, Turnover, Product Categories, Licences And Operating Model. Obtain Review From An Indian Lawyer And Relevant Tax / Licensing Professional Before Launch."
  ]]
];

export default async function LegalPage() {\n  const supabaseUrl=process.env.NEXT_PUBLIC_SUPABASE_URL||"";\n  const supabaseKey=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY||"";\n  let identity:any=null;\n  if(supabaseUrl&&supabaseKey){const db=createClient(supabaseUrl,supabaseKey);const result=await db.from("business_identity_settings").select("business_name,business_type,proprietor_name,official_address,customer_care_email,customer_care_phone,grievance_officer_name,grievance_officer_designation,grievance_officer_email,grievance_officer_phone").eq("id",1).maybeSingle();identity=result.data;}
  return (
    <main style={{maxWidth:900,margin:"0 auto",padding:"32px 18px",color:"var(--foreground, #17221b)"}}>
      <a href="/" style={{textDecoration:"none"}}>← Back</a>
      <h1 style={{fontSize:30,fontWeight:800,marginTop:20}}>Workly Mart · Legal & Policies</h1>
      <p style={{lineHeight:1.6,opacity:.8}}>Customer And Seller Policies For Orders, Payments, Delivery, Returns, Privacy And Marketplace Use.</p>
      <div style={{padding:16,border:"1px solid #d97706",borderRadius:12,margin:"20px 0",lineHeight:1.6}}>
        <strong>Launch Requirement:</strong> Legal Entity Name, Principal Address, Customer Care Contacts And Grievance Officer Details Must Be Completed And Verified Before Public Launch. Do Not Publish Placeholder Or Unverified Registration Numbers.
      </div>
      <nav aria-label="Legal policy contents" style={{display:"flex",flexWrap:"wrap",gap:8,marginBottom:24}}>
        {sections.map(([title])=><a key={title as string} href={"#"+String(title).toLowerCase().replace(/[^a-z0-9]+/g,"-")} style={{padding:"7px 10px",border:"1px solid #8885",borderRadius:20,fontSize:13}}>{title as string}</a>)}
      </nav>
      {sections.map(([title, paragraphs])=><section key={title as string} id={String(title).toLowerCase().replace(/[^a-z0-9]+/g,"-")} style={{padding:"18px 0",borderTop:"1px solid #8884"}}>
        <h2 style={{fontSize:21,fontWeight:750}}>{title as string}</h2>
        {(paragraphs as string[]).map((p,i)=><p key={i} style={{lineHeight:1.7,margin:"10px 0"}}>{p}</p>)}
      </section>)}
    </main>
  );
}
