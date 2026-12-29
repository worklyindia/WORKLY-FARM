const sections = [
  ["Terms Of Use", [
    "Workly Farm Is An India-Focused Marketplace Connecting Customers With Independent Sellers. Sellers Remain Responsible For Accurate Listings, Product Quality, Applicable Licences, Packaging, Invoices And Fulfilment. Nothing In These Terms Limits Rights That Cannot Be Excluded Under Indian Law.",
    "Customers Must Review Product Details, Total Price, Delivery Charges, Return Conditions And Any Applicable Product Declarations Before Confirming An Order. Consent Must Be Express And Affirmative."
  ]],
  ["Privacy Policy", [
    "Personal Information Such As Name, Phone, Email, Delivery Address, Order History, Support Messages And Security Logs Is Used To Operate Accounts, Orders, Payments, Delivery, Fraud Prevention And Legal Compliance.",
    "Relevant Order And Delivery Information May Be Shared With The Seller, Delivery Provider And Payment Provider To Complete The Requested Transaction. Workly Farm Does Not Intentionally Store Full Card Numbers, CVV Or UPI PINs. Payment Credentials Are Handled By The Payment Provider.",
    "The Final Published Notice Must Identify The Legal Data Fiduciary, Privacy Contact, Retention Periods, User Request Process And Applicable Consent / Security Workflows."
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
    "Never Share Card PIN, CVV, OTP, Netbanking Password Or UPI PIN With Workly Farm Support."
  ]],
  ["Seller Terms & Marketplace Rules", [
    "Sellers Must Complete Required Identity, Business, Bank, Tax And Product Verification, And Enter Into The Required Marketplace Seller Agreement Before Selling.",
    "Sellers Must Display Accurate Business Name, Geographic Address, Customer Care / Grievance Contact, Applicable GSTIN / PAN, Product Details, Country Of Origin And Required Licences. Total Price And Mandatory Charge Breakup Must Be Clear.",
    "Sellers Must Honour Orders, Maintain Stock, Issue Required Invoices, Pack Safely, Fulfil Valid Returns / Refunds And Cooperate With Consumer Complaints. Seller Wallet Entries Must Be Supported By Actual Settlement / Invoice Records."
  ]],
  ["Grievance Redressal", [
    "Customers Can Raise An In-App Support Complaint And Track It Using A Ticket Number. The Grievance Officer Must Acknowledge A Complaint Within 48 Hours, Provide A Copy Of The Recorded Complaint And Redress It Within One Month, As Required By Applicable E-Commerce Rules.",
    "National Consumer Helpline: 1915 And consumerhelpline.gov.in. Workly Farm Must Complete Any Required NCH Convergence Partnership; Displaying This Contact Does Not Mean Integration Is Already Active.",
    "The Business Must Publish A Real Grievance Officer Name, Designation, Email And Phone Before Public Launch."
  ]],
  ["Legal Business & Contact Information", [
    "Platform Name: Workly Farm.",
    "Legal Entity Name: MUST BE ADDED AND VERIFIED BEFORE PUBLIC LAUNCH.",
    "Principal / Registered Business Address: MUST BE ADDED AND VERIFIED BEFORE PUBLIC LAUNCH.",
    "Customer Care Email And Mobile: MUST BE ADDED AND TESTED BEFORE PUBLIC LAUNCH.",
    "Grievance Officer Name, Designation, Email And Mobile: MUST BE ADDED AND TESTED BEFORE PUBLIC LAUNCH.",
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
    "Sponsored Listings And Paid Placements Must Be Clearly Identified. Search Results Must Not Be Misleadingly Manipulated. Where Required, The Platform Must Disclose Principal Ranking Parameters And Their Relative Importance.",
    "Where A Price Reduction Is Announced, The Applicable Prior Price And Reduced Price Must Be Displayed. The 2026 E-Commerce Amendment Rules Come Into Force On 1 January 2027 And Include Seller Invoice Prominence, Ranking, Sponsored Listing, Price Reduction And Annual Dark-Pattern Self-Audit Requirements.",
    "The Platform Must Avoid False Urgency, Basket Sneaking, Confirm Shaming, Forced Action, Hidden Charges, Drip Pricing And Misleading Consent. Required Annual Self-Audit And Compliance Certificate Must Be Completed And Displayed."
  ]],
  ["Disclaimer", [
    "Workly Farm Is A Marketplace Platform And Does Not Manufacture Every Product Listed By Independent Sellers. Seller Product Claims And Obligations Remain With The Relevant Seller, Without Limiting Platform Liability Under Applicable Law.",
    "These Policies Are A Compliance-Oriented Draft, Not Legal Advice Or A Government / Provider Approval. Requirements Depend On The Actual Legal Entity, State, Turnover, Product Categories, Licences And Operating Model. Obtain Review From An Indian Lawyer And Relevant Tax / Licensing Professional Before Launch."
  ]]
];

export default function LegalPage() {
  return (
    <main style={{maxWidth:900,margin:"0 auto",padding:"32px 18px",color:"var(--foreground, #17221b)"}}>
      <a href="/" style={{textDecoration:"none"}}>← Back</a>
      <h1 style={{fontSize:30,fontWeight:800,marginTop:20}}>Workly Farm · Legal & Policies</h1>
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
