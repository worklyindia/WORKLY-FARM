import {createClient} from "@supabase/supabase-js";
export const dynamic = "force-dynamic";
const sections = [
  ["About Workly Mart", [
    "Workly Mart Is An India-Focused Online Marketplace Operated As A Proprietorship By Gohil Vishalbhai Muljibhai. The Platform Connects Customers With Independent Sellers And Supports Product Discovery, Order Placement, Payments And Delivery Workflows.",
    "Workly Mart Currently Focuses On Domestic India Transactions. Product Availability, Seller Eligibility, Delivery Serviceability And Payment Options Depend On The Relevant Seller, PIN Code And Provider Support.",
    "Independent Sellers Remain Responsible For Their Product Listings, Product Quality, Applicable Licences, Accurate Descriptions, Packaging, Invoices And Order Fulfilment. Workly Mart Operates The Marketplace And Provides Customer Support And Marketplace Processes Subject To Applicable Law."
  ]],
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
    "Approved Prepaid Refunds Are Initiated To The Original Razorpay Payment Transaction / Payment Source Within 5 Business Days After Approval. After Initiation, Banks / Payment Providers Typically Need Another 5–7 Business Days To Reflect The Credit; Actual Timing Depends On The Issuer And Payment Method.",
    "For COD Orders, Customers May Submit Bank Or UPI Details After Confirmed Return Pickup. Payout Is Released Only After The Returned Parcel Is Received And COD Remittance Is Verified. Workly Mart Then Targets The Bank / UPI Transfer Within 5 Business Days And Records A UTR / Transfer Reference. Never Share OTP Or UPI PIN To Receive A Refund.",
    "Seller Wallet Debits For Seller-Responsible Refunds And Actual Return Charges Are Internal Seller Settlements. They Do Not Reduce The Customer's Approved Refund Entitlement. No Unlawful Or Undisclosed Customer Cancellation / Refund Fee Is Imposed."
  ]],
  ["Return & Replacement Policy", [
    "For Eligible Standard Returns, Customers Should Submit A Request Within 24 Hours After Delivery. Product-Specific Return Eligibility, Exceptions And Any Customer-Payable Return Shipping Cost Must Be Disclosed On The Product Page Before Checkout. This Operational Window Does Not Restrict Statutory Remedies For Defective, Incorrect, Spurious Or Misdescribed Goods.",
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
    "Principal / Registered Business Address And All Branch Addresses (Or A Clear Confirmation That There Are No Other Branches) Must Be Added And Verified Before Public Launch.",
    "Website Name And Details, Customer-Care Email, Landline And Mobile Number Must Be Added And Verified Before Public Launch.",
    "Grievance Officer Name, Designation, Business Email, Landline And Mobile Number Must Be Added And Verified Before Public Launch.",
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
    "The Platform Must Avoid False Urgency, Basket Sneaking, Confirm Shaming, Forced Action, Hidden Charges, Drip Pricing And Misleading Consent. It Must Conduct A Yearly Dark-Pattern Self-Audit And Prominently Display Its Compliance Certificate.",
    "Marketplace Customer Information Must Not Be Used To Sell Marketplace-Branded Goods Through Sellers Or To Promote A Seller As Associated With The Marketplace Unless The Affected Customer Has Given Express And Affirmative Consent. Do Not Collect Bundled Fees For Unrelated Services; The Statutory Loyalty Or Membership Programme Exception Applies."
  ]],
  ["Pricing, Taxes & Marketplace Charges", [
    "All Product Prices Must Be Displayed In Indian Rupees (INR). Applicable Taxes, Delivery Charges, COD Charges And Other Mandatory Fees Must Be Clearly Disclosed Before The Customer Places The Order.",
    "No Hidden Fee, Drip Pricing, Basket Sneaking Or Unrequested Add-On Is Permitted. Any Optional Service Must Require A Separate, Express Customer Choice.",
    "Seller Commission, Platform Fees, Payment Processing Costs And Seller Settlement Deductions Must Be Disclosed In The Seller Agreement And Seller Dashboard Before They Apply. Workly Mart Must Not Invent Or Display A Charge That Is Not Supported By The Applicable Agreement Or Actual Invoice.",
    "Where A Discounted Price Is Advertised, The Prior Price Must Be Calculated And Displayed In Accordance With Applicable Law, Including The 30-Day Lowest Prior Price Rule Effective 1 January 2027."
  ]],
  ["Payment Security, Failed Payments & Chargebacks", [
    "Payment Credentials Such As Full Card Data, CVV, UPI PIN, OTP And Netbanking Password Must Be Entered Only In The Payment Provider's Secure Checkout. Workly Mart Support Must Never Ask A Customer To Share Them.",
    "An Order Is Confirmed As Prepaid Only After Server-Side Verification Of The Payment Provider's Signed Webhook Or Authoritative API Status. A Browser Redirect Or Screenshot Alone Is Not Proof Of Payment.",
    "If A Payment Is Debited But The Order Is Not Confirmed, The Customer Should Contact Workly Mart With The Order Reference And Payment Reference. Duplicate Or Failed Transactions Must Be Reconciled Before A Refund Is Initiated.",
    "Customers May Contact Their Bank Or Payment Provider About A Chargeback Or Unauthorised Transaction. Workly Mart Will Preserve Order, Delivery, Consent And Support Evidence And Respond Through The Applicable Dispute Process. A Chargeback Does Not Remove Any Statutory Consumer Rights.",
    "Razorpay Or Another Payment Provider Facilitates Payment Processing; Product Delivery, Order Cancellation, Return Eligibility And Merchant Refund Decisions Must Be Raised With Workly Mart Through The Published Customer-Care Channel. Use The Payment Provider's Official Support / Refund-Tracking Process For Payment-Reference Or Bank-Credit Questions After A Refund Has Been Initiated."
  ]],
  ["Invoices, Tax & Seller Disclosures", [
    "The Seller Must Issue A Correct Invoice Or Bill Of Supply As Required By Applicable Tax Law And Must Provide Accurate Seller Identity, Address, Product, Quantity, Price, Tax And Marketplace Details.",
    "The Marketplace Must Display Seller Business Name, Geographic Address, Customer Care Details And Other Required Seller Information At The Appropriate Pre-Purchase Stage. Seller Information Must Be Supplied To A Customer After Purchase On A Valid Written Request Where Required.",
    "GSTIN, MSME Registration, FSSAI Licence And Other Government Identification Numbers Must Be Collected Or Displayed Only Where Applicable And Verified. Workly Mart Must Not Claim That A Proprietorship Has A Registration It Does Not Hold.",
    "From 1 January 2027, The Seller Name Must Be Displayed On Each Invoice Clearly And Prominently In The Same Font Size As The Marketplace Name."
  ]],
  ["Account Closure & Personal Data Requests", [
    "Customers May Contact Support To Request Account Closure Or Exercise Applicable Personal-Data Rights. Requests Must Be Verified Before Action Is Taken.",
    "Account Closure Does Not Automatically Erase Transaction, Tax, Fraud-Prevention, Dispute Or Other Records That Must Be Retained Under Applicable Law. Data No Longer Required Must Be Deleted Or De-Identified According To The Applicable Retention Schedule.",
    "The Privacy Notice Must Explain The Actual Request Channel, Verification Steps, Retention Exceptions And Expected Handling Process. Do Not Promise Instant Or Absolute Erasure Where Legal Retention Duties Apply."
  ]],
  ["Warranty, Guarantee & Product Complaints", [
    "Any Manufacturer Or Seller Warranty / Guarantee, Its Duration, Coverage, Exclusions And Claim Contact Must Be Disclosed On The Product Page Before Purchase Where Applicable.",
    "A Warranty Does Not Replace Statutory Remedies For Goods That Are Defective, Deficient, Spurious Or Materially Different From Their Description.",
    "Customers Should Raise Product Complaints Through Help & Support With The Order Reference, Issue Description And Supporting Photos Or Documents. Workly Mart Will Route The Case To The Responsible Seller And Track The Resolution."
  ]],
  ["Disclaimer", [
    "Workly Mart Is A Marketplace Platform And Does Not Manufacture Every Product Listed By Independent Sellers. Seller Product Claims And Obligations Remain With The Relevant Seller, Without Limiting Platform Liability Under Applicable Law.",
    "These Policies Are A Compliance-Oriented Draft, Not Legal Advice Or A Government / Provider Approval. Requirements Depend On The Actual Legal Entity, State, Turnover, Product Categories, Licences And Operating Model. Obtain Review From An Indian Lawyer And Relevant Tax / Licensing Professional Before Launch."
  ]]
];

export default async function LegalPage() {
  const supabaseUrl=process.env.NEXT_PUBLIC_SUPABASE_URL||"";
  const supabaseKey=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY||"";
  let identity:any=null;
  if(supabaseUrl&&supabaseKey){const db=createClient(supabaseUrl,supabaseKey);const result=await db.from("business_identity_public").select("business_name,business_type,proprietor_name,website_url,support_hours,official_address,customer_care_email,customer_care_phone,customer_care_landline,customer_care_mobile,branch_addresses,grievance_officer_name,grievance_officer_designation,grievance_officer_email,grievance_officer_phone,grievance_officer_landline,grievance_officer_mobile,gstin,msme_registration_number,fssai_license_number,gstin_verified,msme_verified,fssai_verified").eq("id",1).maybeSingle();identity=result.data;}
  const identityComplete=Boolean(identity?.website_url&&identity?.official_address&&identity?.customer_care_email&&identity?.branch_addresses&&identity?.customer_care_landline&&identity?.customer_care_mobile&&identity?.customer_care_email&&identity?.grievance_officer_name&&identity?.grievance_officer_designation&&identity?.grievance_officer_email&&identity?.grievance_officer_landline&&identity?.grievance_officer_mobile);
  return (
    <main style={{maxWidth:900,margin:"0 auto",padding:"32px 18px",color:"var(--foreground, #17221b)"}}>
      <a href="/" style={{textDecoration:"none"}}>← Back</a>
      <h1 style={{fontSize:30,fontWeight:800,marginTop:20}}>Workly Mart · Legal & Policies</h1>
      <p style={{lineHeight:1.6,opacity:.8}}>Customer And Seller Policies For Orders, Payments, Delivery, Returns, Privacy And Marketplace Use.</p>
      <div style={{padding:16,border:"1px solid #d97706",borderRadius:12,margin:"20px 0",lineHeight:1.6}}>
        <strong>{identityComplete?"Business Contact Details":"Launch Requirement"}:</strong> {identityComplete?"Business identity and grievance contacts are populated from Admin settings. Verify that they are accurate before launch.":"Official address, customer-care contacts and Grievance Officer details are still incomplete in Admin settings. Complete and verify them before public launch."}
      </div>
      <nav aria-label="Quick links" style={{display:"flex",flexWrap:"wrap",gap:10,marginBottom:18}}>
        {["About Us","Contact Us","Pricing","Terms & Conditions","Privacy Policy","Refund Policy","Return Policy","Shipping Policy","Payment Policy","Seller Terms","Grievance Redressal"].map((label,i)=><a key={label} href={["/about-us","/contact-us","/pricing","/terms-and-conditions","/privacy-policy","/refund-policy","/return-policy","/shipping-policy","/payment-policy","/seller-terms","/grievance-redressal"][i]}>{label}</a>)}
      </nav>
      <nav aria-label="Legal policy contents" style={{display:"flex",flexWrap:"wrap",gap:8,marginBottom:24}}>
        {sections.map(([title])=><a key={title as string} href={"#"+String(title).toLowerCase().replace(/[^a-z0-9]+/g,"-")} style={{padding:"7px 10px",border:"1px solid #8885",borderRadius:20,fontSize:13}}>{title as string}</a>)}
      </nav>
      {sections.map(([title, paragraphs])=><section key={title as string} id={String(title).toLowerCase().replace(/[^a-z0-9]+/g,"-")} style={{padding:"18px 0",borderTop:"1px solid #8884"}}>
        <h2 style={{fontSize:21,fontWeight:750}}>{title as string}</h2>
        {(paragraphs as string[]).map((p,i)=><p key={i} style={{lineHeight:1.7,margin:"10px 0"}}>{p}</p>)}
        {title==="Legal Business & Contact Information"&&<div style={{lineHeight:1.8,marginTop:12}}>
          <p><strong>Trade / Business Name:</strong> {identity?.business_name||"Workly Mart"}</p>
          <p><strong>Business Type:</strong> {identity?.business_type||"Proprietorship"}</p>
          <p><strong>Legal Name / Proprietor:</strong> {identity?.proprietor_name||"Gohil Vishalbhai Muljibhai"}</p>
          {identity?.website_url&&<p><strong>Website:</strong> <a href={identity.website_url}>{identity.website_url}</a></p>}
          <p><strong>Official Business Address:</strong> {identity?.official_address||"Pending Admin Update"}</p>
          <p><strong>Customer-Care Email:</strong> {identity?.customer_care_email||"Pending Admin Update"}</p>
          <p><strong>Customer-Care Landline:</strong> {identity?.customer_care_landline||"Pending Admin Update"}</p>\n          <p><strong>Customer-Care Mobile:</strong> {identity?.customer_care_mobile||"Pending Admin Update"}</p>
          {identity?.support_hours&&<p><strong>Support Hours:</strong> {identity.support_hours}</p>}
          <p><strong>Grievance Officer:</strong> {identity?.grievance_officer_name||"Pending Admin Update"}</p>
          <p><strong>Designation:</strong> {identity?.grievance_officer_designation||"Grievance Officer"}</p>
          <p><strong>Grievance Officer Email:</strong> {identity?.grievance_officer_email||"Pending Admin Update"}</p>
          <p><strong>Grievance Officer Landline:</strong> {identity?.grievance_officer_landline||"Pending Admin Update"}</p>\n          <p><strong>Grievance Officer Mobile:</strong> {identity?.grievance_officer_mobile||"Pending Admin Update"}</p>
          {identity?.gstin_verified&&identity?.gstin&&<p><strong>GSTIN:</strong> {identity.gstin}</p>}
          {identity?.msme_verified&&identity?.msme_registration_number&&<p><strong>MSME / Udyam Registration:</strong> {identity.msme_registration_number}</p>}
          {identity?.fssai_verified&&identity?.fssai_license_number&&<p><strong>FSSAI Registration:</strong> {identity.fssai_license_number}</p>}
        </div>}
      </section>)}
      <footer aria-label="Workly Mart Legal Links" style={{borderTop:"1px solid #8885",paddingTop:18,marginTop:20,display:"flex",flexWrap:"wrap",gap:12}}>
        {["About Us","Contact Us","Pricing","Terms & Conditions","Privacy Policy","Refund Policy","Return Policy","Shipping Policy","Payment Policy","Seller Terms","Grievance Redressal","Product Safety","Prohibited Products","Ranking & Sponsored Listings","Disclaimer"].map((label,i)=><a key={label} href={["/about-us","/contact-us","/pricing","/terms-and-conditions","/privacy-policy","/refund-policy","/return-policy","/shipping-policy","/payment-policy","/seller-terms","/grievance-redressal","/product-safety","/prohibited-products","/ranking-and-sponsored-listings","/disclaimer"][i]}>{label}</a>)}
      </footer>
    </main>
  );
}
