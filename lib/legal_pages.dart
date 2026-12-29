import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<Map<String, dynamic>?> _loadBusinessIdentity() async {
  try {
    return await Supabase.instance.client.from('business_identity_public').select('business_name,business_type,proprietor_name,website_url,support_hours,official_address,branch_addresses,customer_care_email,customer_care_phone,customer_care_landline,customer_care_mobile,grievance_officer_name,grievance_officer_designation,grievance_officer_email,grievance_officer_phone,grievance_officer_landline,grievance_officer_mobile,gstin,msme_registration_number,fssai_license_number,gstin_verified,msme_verified,fssai_verified').eq('id', 1).maybeSingle();
  } catch (_) {
    return null;
  }
}

class LegalPoliciesPage extends StatelessWidget {
  const LegalPoliciesPage({super.key});

  static const _pages = <_Policy>[
    _Policy('About Workly Mart', Icons.storefront_outlined, [
      'Workly Mart Is An India-Focused Online Marketplace Operated As A Proprietorship By Gohil Vishalbhai Muljibhai. The Platform Connects Customers With Independent Sellers And Supports Product Discovery, Order Placement, Payments And Delivery Workflows.',
      'Workly Mart Currently Focuses On Domestic India Transactions. Product Availability, Seller Eligibility, Delivery Serviceability And Payment Options Depend On The Relevant Seller, PIN Code And Provider Support.',
      'Independent Sellers Remain Responsible For Their Product Listings, Product Quality, Applicable Licences, Accurate Descriptions, Packaging, Invoices And Order Fulfilment. Workly Mart Operates The Marketplace And Provides Customer Support And Marketplace Processes Subject To Applicable Law.'
    ]),
    _Policy('Terms Of Use', Icons.description_outlined, [
      'These Terms Govern Access To And Use Of Workly Mart. By Browsing, Registering, Placing An Order Or Selling Through The Platform, You Agree To These Terms.',
      'Workly Mart Provides A Marketplace Where Independent Sellers List Products. Unless A Product Listing Clearly States Otherwise, The Seller Is Responsible For Product Accuracy, Quality, Packaging, Applicable Licences And Fulfilment. Workly Mart Facilitates Marketplace Discovery, Payments And Delivery Workflows.',
      'Customers Must Provide Accurate Contact And Delivery Details, Review Product Information And Confirm Orders Through An Explicit Action. No Pre-Ticked Consent Or Unrequested Add-On Must Be Used.',
      'Prices, Taxes, Delivery Charges, Return Costs, Product Quantity, Best-Before Dates And Other Mandatory Product Information Must Be Displayed Before Purchase Where Applicable.',
      'Workly Mart May Restrict Listings Or accounts for fraud, unlawful goods, safety concerns, abuse or breach of these Terms, while preserving order records and applicable consumer rights.',
      'Nothing In These Terms Excludes Rights Or Remedies That Cannot Be Excluded Under Indian Law. If A Term Conflicts With Applicable Law, The Law Prevails.'
    ]),
    _Policy('Privacy Policy', Icons.privacy_tip_outlined, [
      'Workly Mart Uses Personal Information To Create Accounts, Process Orders, Arrange Delivery, Provide Customer Support, Prevent Fraud, Process Refunds And Meet Legal Obligations.',
      'Information May Include Name, Phone Number, Email, Delivery Address, Order Details, Seller Details, Device And Security Logs, Support Messages And Payment Status. Workly Mart Does Not Intentionally Store Full Card Numbers, CVV Or UPI PINs. Payment Credentials Are Handled By The Payment Provider.',
      'Information Needed For Delivery Is Shared With The Relevant Seller And Delivery Service Provider. Payment Information Needed To Complete A Transaction Is Shared With The Payment Provider. Information May Also Be Disclosed Where Required By Law Or A Valid Legal Request.',
      'Access Is Limited By Role And Security Controls. Customers Can Request Access, Correction Or Deletion Subject To Legal, accounting, fraud-prevention And order-record retention requirements.',
      'Do Not Send Passwords, OTPs, Card PINs Or UPI PINs To Customer Support. Report Suspected Account Or Data Security Incidents Through The Contact And Grievance Channels.',
      'The Final Published Policy Must Identify The Data Fiduciary, Its Privacy Contact, Applicable Retention Periods, Grievance Contact And Any Required Consent Or Notice Workflows.',
      'India Has Notified A Phased Commencement Schedule For The Digital Personal Data Protection Act, 2023 And DPDP Rules, 2025. The Business Must Implement Each Applicable Notice, Consent, Security, Retention, Data-Principal Rights And Grievance Requirement By Its Statutory Commencement Date; Do Not Describe All Provisions As Already In Force Before Their Scheduled Date.',
      'The DPDP Commencement Notification Dated 13 November 2025 Brings Different Provisions Into Force In Phases: Certain Provisions From 13 November 2025, Specified Provisions After One Year, And The Main Processing, Notice, Consent, Rights And Security Duties After Eighteen Months (13 May 2027). Workly Mart Must Track The Exact Commencement Of Each Applicable Provision.'
    ]),
    _Policy('Refund & Cancellation Policy', Icons.currency_rupee, [
      'Customers May Request Cancellation While An Order Is Still Eligible And Before The Delivery Courier Has Taken Handover. Once Courier Handover Is Confirmed, The Customer Cancellation Option Is Disabled; Eligible Return Or Refund Rights Remain Available Under This Policy And Applicable Law.',
      'For Prepaid Orders, An Approved Refund Is Initiated Through The Original Razorpay Payment Transaction Or Original Payment Source Within 5 Business Days After Approval. After Initiation, Banks / Payment Providers Typically Need Another 5–7 Business Days To Reflect The Credit; Actual Timing Depends On The Issuer And Payment Method. The Refund Reference And Status Are Shown When Available.',
      'For Cash On Delivery Orders, A Customer Can Submit Bank Account Or UPI Details After A Confirmed Return Pickup. The Payout Is Not Released Merely Because Details Were Submitted. The Returned Parcel Must Be Received And The COD Remittance / Settlement Must Be Verified Before An Admin Approves The Payout.',
      'COD Refund Payouts Are Manually Transferred To The Verified Bank Account Or UPI Destination Within A Target Of 5 Business Days After The Returned Parcel Is Received And COD Remittance Is Verified. The Transfer Reference / UTR Is Recorded In The Order Refund Details. Never Share OTP, UPI PIN Or Card PIN To Receive A Refund.',
      'A Refund Request Is Reviewed Against The Order, Return Reason, Product Evidence, Delivery Events And Seller Response. Approved Refunds Are Processed Within A Reasonable Period And Applicable Legal / Payment-System Requirements.',
      'The Seller Wallet May Be Debited For A Seller-Responsible Refund And Applicable Actual Return Charges Under The Seller Agreement. A Negative Seller Wallet Balance May Be Carried Forward And Offset Against Future Seller Credits. This Internal Seller Settlement Does Not Reduce The Customer Refund Entitlement.',
      'No Customer-Facing Refund Or Cancellation Charge Will Be Imposed Unless It Is Lawful, Fair, Clearly Disclosed Before Purchase And Permitted For The Specific Case. Statutory Consumer Remedies Are Not Restricted By A Platform Time Limit.'
    ]),
    _Policy('Return & Replacement Policy', Icons.assignment_return_outlined, [
      'For Eligible Standard Returns, Customers Should Submit A Request Within 24 Hours After Delivery. Product-Specific Return Eligibility, Exceptions And Any Customer-Payable Return Shipping Cost Must Be Shown On The Product Page Before Checkout. This Operational Window Does Not Restrict Statutory Remedies For Defective, Incorrect, Spurious Or Misdescribed Goods.',
      'Products That Are Damaged, Defective, Incorrect, Spurious, Incomplete Or Materially Different From Their Listing Must Be Reviewed For A Remedy In Accordance With Applicable Law. A Seller Cannot Reject A Valid Consumer Remedy Merely By Displaying A No-Return Label.',
      'For A Change-Of-Mind Return, A Return May Be Accepted Only Where The Product Listing Offers That Option And The Customer Accepts Any Clearly Disclosed Return Shipping Cost Before The Request.',
      'For Wrong, Damaged Or Defective Products, The Seller Bears The Applicable Reverse Delivery Charge Where The Seller Is Responsible, Subject To Evidence And Applicable Law. Any Charge Is Based On The Actual Verifiable Delivery Invoice, Not An Invented Flat Amount.',
      'Customers Should Submit Clear Photos Or Video, Order Details And A Short Reason. Keep The Product, Original Packaging, Accessories And Labels Until The Return Is Completed.',
      'A Return Pickup Is Arranged Only After Eligibility And Pickup Address Checks. Refund Approval Depends On The Return Workflow, Receipt / inspection Where Relevant, And Applicable Consumer Rights.'
    ]),
    _Policy('Shipping & Delivery Policy', Icons.local_shipping_outlined, [
      'Workly Mart Currently Supports Domestic India Orders Only. International Shipping Is Not Available Until It Is Explicitly Enabled And Disclosed.',
      'Delivery Availability, Estimated Delivery Date, Delivery Fee And Available Speed Options Are Shown At Checkout Or On The Product Page Where Supported. Estimates Are Not Guaranteed Delivery Commitments.',
      'Delivery Is Arranged Through Available Delivery Partners. The Customer-Facing Platform Uses The Term Delivery. A Tracking Number, Tracking Link And Status Are Shown When The Delivery Partner Supplies Them.',
      'A Seller Must Provide Accurate Pickup Address, Contact Details, Package Weight, Dimensions, Product Description And Required Documents. The Seller Must Pack Products Safely And Hand Them Over Only Against A Valid Pickup / Handover Record.',
      'Delivery Charges May Vary By Pickup And Delivery PIN Code, Distance, Weight, Dimensions, Serviceability, COD, Speed And Applicable Taxes. The Actual Delivery Invoice Is Used For Seller Settlement Where Reconciliation Is Supported.',
      'COD Collections Are Remitted To The Merchant According To The Delivery Partner Account Settlement Cycle And Reconciliation Rules; A Delivered Scan Does Not Mean The COD Amount Is Already Credited. Workly Mart Must Verify The Remittance Before Authorising A COD Customer Refund.',
      'Sellers Must Preserve Pickup Manifests, Package Photos, Delivery Proof And Tracking Records. Damage, Tampering, Shortage, Fake Delivery And Loss Claims Must Be Raised Within The Applicable Courier Claim Window; Late Claims May Be Rejected Under The Carrier Agreement.',
      'If Delivery Fails, The Customer Should Keep Their Phone Available And Contact Support. NDR, Reattempt, RTO, Lost Parcel And Damage Claims Are Handled Using Delivery Partner Events And Evidence.'
    ]),
    _Policy('Payments & Cash On Delivery', Icons.payments_outlined, [
      'Available Payment Methods Are Displayed At Checkout. Online Payments Are Processed By The Configured Payment Provider. Workly Mart Receives Payment Status And Transaction References Needed To Manage The Order.',
      'Do Not Share Card PIN, CVV, OTP, Netbanking Password Or UPI PIN With Anyone. Workly Mart Support Will Never Ask For These Credentials.',
      'An Order Is Treated As Prepaid Only After Server-Side Payment Verification. A Client-Side Success Screen Alone Is Not Proof Of Payment.',
      'COD Availability Depends On Delivery Serviceability, Seller Settings, Risk Checks And Provider Support. COD Collection And Remittance Must Be Reconciled Before A COD Refund Payout Is Marked Paid.',
      'Payment Fees, Taxes, Delivery Charges And Any Other Mandatory Charges Must Be Shown Before The Customer Confirms The Order. No Hidden Fee Is Added After Confirmation.'
    ]),
    _Policy('Seller Terms & Marketplace Rules', Icons.storefront_outlined, [
      'Sellers Must Complete The Required Identity, Business, Bank, Tax And Product Verification Requested For Their Business Type. Approval Is Not A Government Licence Or A Guarantee Of Product Quality.',
      'Sellers Must Display Their Business Name (Whether Registered Or Not), Geographic Address, Customer Care Number, Website Details And Email Where Available, Seller Rating Or Aggregated Feedback, And Other Required Seller Information. Applicable Government-Issued Identification Numbers, Including GSTIN Or MSME Registration Number, Must Be Collected And Displayed Where Required.',
      'Sellers Must Have The Required Marketplace Agreement, Honour Orders, Keep Stock Accurate, Issue Required Invoices, Pack And Dispatch Safely, Handle Valid Returns And Refunds, And Cooperate With Consumer Complaints.',
      'Before Purchase, Sellers Must Disclose Country Of Origin, Best-Before / Use-By Date Where Applicable, Return / Refund / Exchange Terms, Warranty / Guarantee, Delivery And Shipping, Return Shipping Cost, Payment Modes, Grievance Process, Product Quantity And All Mandatory Charges.',
      'Seller Wallet Entries Are Ledger Records, Not A Bank Account. Delivery, Return And Refund Debits Must Be Supported By Actual Transaction / Invoice Evidence And The Seller Agreement. Negative Balances May Be Offset Against Future Credits As Disclosed To The Seller.',
      'Workly Mart May Suspend Listings Or Seller Access For Counterfeit, Unsafe, Prohibited, Misleading Or Unlawful Products, Repeated Non-Fulfilment, Fraud Or Legal Requests.'
    ]),
    _Policy('Grievance Redressal', Icons.support_agent_outlined, [
      'For An Order, Payment, Delivery, Return, Refund, Privacy Or Seller Complaint, Use The In-App Help / Support Channel And Keep The Complaint Ticket Number.',
      'The Grievance Officer Must Acknowledge A Consumer Complaint Within 48 Hours, Provide The Complainant A Copy Of The Complaint As Recorded, And Redress It Within One Month Of Receipt. From 1 January 2027, The Marketplace Must Also Become A Partner In The National Consumer Helpline Convergence Process.',
      'A Complaint Should Include The Order ID, Registered Phone Or Email, Issue Category, Relevant Dates And Supporting Evidence. Do Not Include Passwords, OTPs, UPI PINs Or Full Card Details.',
      'National Consumer Helpline: 1915 Or consumerhelpline.gov.in. Workly Mart Must Complete Any Required NCH Convergence / Partnership Process; A Link Here Does Not Mean That Integration Has Already Been Completed.',
      'The Business Must Publish The Grievance Officer Name, Designation, Business Email And Phone Number Before Launch. These Details Must Be Kept Current.'
    ]),
    _Policy('Contact & Business Information', Icons.contact_support_outlined, [
      'Platform / Trade Name: Workly Mart.',
      'Legal Entity / Proprietor Name: Gohil Vishalbhai Muljibhai (Proprietorship).',
      'Registered / Principal Business Address: To Be Supplied And Verified Before Public Launch.',
      'Website Name And Details, Principal Address Of Headquarters And Every Branch, Customer Care Email, Landline And Mobile Numbers: Must Be Added And Verified Before Public Launch.',
      'Grievance Officer Name, Designation, Business Email, Landline And Mobile Number: Must Be Added And Tested Before Public Launch.',
      'GSTIN, PAN, FSSAI Licence / Registration And Other Registrations: Display Only Where Applicable And After Verification. Do Not Publish Placeholder Or Unverified Numbers.',
      'The Platform Must Not Be Treated As Legally Ready Until All Required Business Identity And Contact Fields Above Are Completed.'
    ]),
    _Policy('Product, Food Safety & Labelling', Icons.verified_outlined, [
      'Sellers Must List Only Products They Are Legally Permitted To Sell And Must Obtain All Licences / Registrations Applicable To Their Product And Business.',
      'For Food Products, Sellers Must Comply With Applicable FSSAI Requirements, Food Labelling, Hygiene, Storage, Packaging, Batch, Net Quantity, Best-Before / Use-By And Traceability Requirements.',
      'For Packaged Commodities, Sellers Must Provide Applicable Legal Metrology Declarations Such As Manufacturer / Packer Details, Generic Product Name, Net Quantity, MRP, Consumer Care Details And Country Of Origin Where Required.',
      'Product Photos, Descriptions, Grade, Variety, Unit, Quantity, Price, Origin And Availability Must Be Truthful. Do Not Claim Organic, Certified, Chemical-Free Or Similar Status Without Valid Supporting Evidence.',
      'Workly Mart May Request Licence Details, Invoices, Labelling Images Or Other Evidence And May Hide A Listing While A Safety Or Compliance Concern Is Reviewed.'
    ]),
    _Policy('Prohibited & Restricted Products', Icons.gpp_bad_outlined, [
      'Do Not List Illegal Goods, Counterfeit Goods, Stolen Goods, Hazardous Or Restricted Chemicals, Weapons, Explosives, Controlled Drugs, Tobacco / Nicotine Products Or Any Other Product Prohibited By Applicable Law Or Delivery / Payment Provider Rules.',
      'Restricted Food, Agricultural Inputs, Seeds, Fertilisers, Pesticides, Medicines, Alcohol And Other Regulated Categories May Be Listed Only If Workly Mart Has Enabled The Category And The Seller Has All Required Licences And Approvals.',
      'A Product May Be Legal To Sell But Still Be Unacceptable For A Particular Courier Or Transport Mode. Sellers Must Check Carrier Acceptance Before Listing Or Booking. Dangerous Chemicals, Insecticides, Fertilisers, Poisons, Flammable Liquids, Aerosols, Batteries And Other Restricted Goods May Be Refused By Delivery Partners.',
      'Sellers Must Not Use Misleading Health, Safety, Origin, Certification Or Performance Claims. Workly Mart May Remove Listings And Report Suspected Illegal Activity To Competent Authorities Where Required.'
    ]),
    _Policy('Advertising, Rankings & User Choices', Icons.campaign_outlined, [
      'Sponsored Listings And Paid Placements Must Be Clearly Identified As Sponsored Or Advertisements. They Must Not Be Presented As Ordinary Organic Search Results.',
      'Search Results Must Not Be Manipulated To Mislead Users In View Of Their Search Query. The Platform Must Publicly Explain, In Plain And Intelligible Language, Its Main Ranking Parameters In Descending Order Of Significance And The Relative Importance Of Those Parameters.',
      'Where A Price Reduction Is Announced, Show The Reduced Price And The Lowest Price Charged During The 30 Days Before The Reduction Announcement. Promotional Claims Must Be Genuine And Verifiable.',
      'The Platform Must Avoid Dark Patterns Such As False Urgency, Basket Sneaking, Confirm Shaming, Forced Action, Hidden Charges, Drip Pricing And Misleading Consent. Required Periodic Self-Audits And Compliance Disclosures Must Be Completed By The Business.',
      'From 1 January 2027, The Seller Name Must Appear Clearly And Prominently On Each Invoice In The Same Font Size As The Marketplace Name. The Platform Must Conduct A Yearly Dark-Pattern Self-Audit And Prominently Display Its Compliance Certificate.',
      'Marketplace Customer Information Must Not Be Used To Sell Marketplace-Branded Goods Through Sellers Or To Promote A Seller As Associated With The Marketplace Unless The Affected Customer Has Given Express And Affirmative Consent. Do Not Collect Bundled Fees For Unrelated Services; The Statutory Loyalty Or Membership Programme Exception Applies.'
    ]),
    _Policy('Pricing, Taxes & Marketplace Charges', Icons.price_change_outlined, [
      'All Product Prices Must Be Displayed In Indian Rupees (INR). Applicable Taxes, Delivery Charges, COD Charges And Other Mandatory Fees Must Be Clearly Disclosed Before The Customer Places The Order.',
      'No Hidden Fee, Drip Pricing, Basket Sneaking Or Unrequested Add-On Is Permitted. Optional Services Must Require A Separate, Express Customer Choice.',
      'Seller Commission, Platform Fees, Payment Processing Costs And Seller Settlement Deductions Must Be Disclosed In The Seller Agreement And Seller Dashboard Before They Apply. Every Deduction Must Be Supported By The Applicable Agreement And Actual Transaction / Invoice.',
      'Where A Discounted Price Is Advertised, The Prior Price Must Be Calculated And Displayed In Accordance With Applicable Law, Including The 30-Day Lowest Prior Price Rule Effective 1 January 2027.'
    ]),
    _Policy('Payment Security & Chargebacks', Icons.security_outlined, [
      'Full Card Data, CVV, UPI PIN, OTP And Netbanking Password Must Be Entered Only In The Payment Provider Secure Checkout. Workly Mart Support Must Never Ask A Customer To Share Them.',
      'An Order Is Confirmed As Prepaid Only After Server-Side Verification Of The Payment Provider Signed Webhook Or Authoritative API Status. A Browser Redirect Or Screenshot Alone Is Not Proof Of Payment.',
      'If A Payment Is Debited But The Order Is Not Confirmed, Contact Workly Mart With The Order Reference And Payment Reference. Duplicate Or Failed Transactions Must Be Reconciled Before A Refund Is Initiated.',
      'Customers May Contact Their Bank Or Payment Provider About An Unauthorised Transaction Or Chargeback. Workly Mart Will Preserve Order, Delivery, Consent And Support Evidence And Respond Through The Applicable Dispute Process.',
      'Razorpay Or Another Payment Provider Facilitates Payment Processing; Product Delivery, Order Cancellation, Return Eligibility And Merchant Refund Decisions Must Be Raised With Workly Mart Through The Published Customer-Care Channel. Use The Payment Provider Official Support / Refund-Tracking Process For Payment-Reference Or Bank-Credit Questions After A Refund Has Been Initiated.'
    ]),
    _Policy('Invoices, Tax & Seller Disclosures', Icons.receipt_long_outlined, [
      'The Seller Must Issue A Correct Invoice Or Bill Of Supply As Required By Applicable Tax Law And Must Provide Accurate Seller Identity, Address, Product, Quantity, Price, Tax And Marketplace Details.',
      'The Marketplace Must Display Seller Business Name, Geographic Address, Customer Care Details And Other Required Seller Information At The Appropriate Pre-Purchase Stage. Seller Information Must Be Supplied To A Customer After Purchase On A Valid Written Request Where Required.',
      'GSTIN, MSME Registration, FSSAI Licence And Other Government Identification Numbers Must Be Collected Or Displayed Only Where Applicable And Verified. Workly Mart Must Not Claim A Registration That The Proprietorship Does Not Hold.',
      'From 1 January 2027, The Seller Name Must Be Displayed On Each Invoice Clearly And Prominently In The Same Font Size As The Marketplace Name.'
    ]),
    _Policy('Account Closure & Personal Data Requests', Icons.person_remove_outlined, [
      'Customers May Contact Support To Request Account Closure Or Exercise Applicable Personal-Data Rights. Requests Must Be Verified Before Action Is Taken.',
      'Account Closure Does Not Automatically Erase Transaction, Tax, Fraud-Prevention, Dispute Or Other Records That Must Be Retained Under Applicable Law. Data No Longer Required Must Be Deleted Or De-Identified According To The Applicable Retention Schedule.',
      'The Privacy Notice Must Explain The Actual Request Channel, Verification Steps, Retention Exceptions And Expected Handling Process. Do Not Promise Instant Or Absolute Erasure Where Legal Retention Duties Apply.'
    ]),
    _Policy('Warranty & Product Complaints', Icons.verified_user_outlined, [
      'Any Manufacturer Or Seller Warranty / Guarantee, Its Duration, Coverage, Exclusions And Claim Contact Must Be Disclosed On The Product Page Before Purchase Where Applicable.',
      'A Warranty Does Not Replace Statutory Remedies For Goods That Are Defective, Deficient, Spurious Or Materially Different From Their Description.',
      'Customers Should Raise Product Complaints Through Help & Support With The Order Reference, Issue Description And Supporting Photos Or Documents. Workly Mart Will Route The Case To The Responsible Seller And Track The Resolution.'
    ]),
    _Policy('Disclaimer & Legal Notices', Icons.info_outline, [
      'Workly Mart Is A Marketplace Platform And Does Not Manufacture Every Product Listed By Independent Sellers. Product-Specific Claims And Seller Obligations Remain With The Relevant Seller, Without Limiting Any Platform Liability Under Applicable Law.',
      'Delivery Estimates, Availability And Tracking Events Depend On Seller And Delivery Partner Systems. A Tracking Status May Be Delayed Or Corrected When The Delivery Partner Sends Updated Information.',
      'These Pages Are A Compliance-Oriented Draft And Are Not A Substitute For A Review By An Indian Lawyer, Chartered Accountant Or Relevant Licensing Professional. Requirements Depend On The Actual Legal Entity, Product Categories, Turnover, State And Operating Model.',
      'The Business Must Review And Update These Policies Whenever Applicable Law, Provider Terms, Product Categories Or Business Operations Change.'
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Legal & Policies')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.policy_outlined, color: Theme.of(context).colorScheme.primary, size: 28),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Policies For Customers And Sellers\nRead The Rules That Apply To Orders, Payments, Delivery, Returns And Marketplace Use.',
                      style: TextStyle(fontWeight: FontWeight.w600, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final page in _pages)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(page.icon, color: Theme.of(context).colorScheme.primary),
                title: Text(page.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => _PolicyDetailPage(policy: page)),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Important: Business Identity, Address, Customer Care And Grievance Officer Details Must Be Completed And Verified Before Public Launch.',
            style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _Policy {
  const _Policy(this.title, this.icon, this.paragraphs);
  final String title;
  final IconData icon;
  final List<String> paragraphs;
}

class _PolicyDetailPage extends StatelessWidget {
  const _PolicyDetailPage({required this.policy});
  final _Policy policy;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(policy.title)),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(policy.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          if (policy.title == 'Contact & Business Information')
            FutureBuilder<Map<String, dynamic>?>(
              future: _loadBusinessIdentity(),
              builder: (context, snapshot) {
                final data = snapshot.data ?? <String, dynamic>{};
                Widget line(String label, String? value) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('$label: ${(value == null || value.trim().isEmpty) ? 'Pending Admin Update' : value}', style: const TextStyle(height: 1.5)),
                );
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: snapshot.connectionState == ConnectionState.waiting
                      ? const LinearProgressIndicator()
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          line('Trade / Business Name', data['business_name']?.toString() ?? 'Workly Mart'),
                          line('Business Type', data['business_type']?.toString() ?? 'Proprietorship'),
                          line('Legal Name / Proprietor', data['proprietor_name']?.toString() ?? 'Gohil Vishalbhai Muljibhai'),
                          if ((data['website_url']?.toString() ?? '').isNotEmpty) line('Website', data['website_url']?.toString()),
                          line('Principal / Head Office Address', data['official_address']?.toString()),\n                          line('All Branch Addresses', data['branch_addresses']?.toString()),
                          line('Customer-Care Email', data['customer_care_email']?.toString()),
                          line('Customer-Care Landline', data['customer_care_landline']?.toString()),\n                          line('Customer-Care Mobile', data['customer_care_mobile']?.toString()),
                          if ((data['support_hours']?.toString() ?? '').isNotEmpty) line('Support Hours', data['support_hours']?.toString()),
                          line('Grievance Officer', data['grievance_officer_name']?.toString()),
                          line('Designation', data['grievance_officer_designation']?.toString()),
                          line('Grievance Officer Email', data['grievance_officer_email']?.toString()),
                          line('Grievance Officer Landline', data['grievance_officer_landline']?.toString()),\n                          line('Grievance Officer Mobile', data['grievance_officer_mobile']?.toString()),
                          if (data['gstin_verified'] == true) line('GSTIN', data['gstin']?.toString()),
                          if (data['msme_verified'] == true) line('MSME / Udyam Registration', data['msme_registration_number']?.toString()),
                          if (data['fssai_verified'] == true) line('FSSAI Registration', data['fssai_license_number']?.toString()),
                        ]),
                  ),
                );
              },
            ),
          for (var i = 0; i < policy.paragraphs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 15),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${i + 1}. ', style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800)),
                  Expanded(child: Text(policy.paragraphs[i], style: const TextStyle(height: 1.5))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
