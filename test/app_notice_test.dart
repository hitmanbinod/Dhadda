// Payment app notifications. Every sample and name is made up.
import 'package:expense/sync/app_notice.dart';
import 'package:expense/sync/sms_parse.dart';
import 'package:flutter_test/flutter_test.dart';

const _esewa = 'com.f1soft.esewa';
const _wallet = 'com.google.android.apps.walletnfcrel';

/// [want]: 'out 90', 'in 5 Anna', 'ask 12.8', 'own out 100', 'foreign',
/// 'code', 'failed', 'offer', 'request' or 'none'. A name after the amount is
/// the merchant; '-' means there must be none.
typedef _Sample = (
  String currency,
  String package,
  String label,
  String title,
  String text,
  String want,
);

const _samples = <_Sample>[
  // eSewa, as the plan's table has it.
  (
    'NPR',
    _esewa,
    'eSewa',
    'Fonepay Payment',
    'Your transaction of Rs. 90.0 for Fonepay Payment has been successfully completed.',
    'out 90 -',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Send Money',
    'You have successfully transferred Rs. 320.0 to Sita Sharma.',
    'out 320 Sita Sharma',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Bank Withdraw',
    'Your transaction of Rs. 100.0 for Bank Withdraw has been successfully completed.',
    'own out 100',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Hari Thapa',
    'You have received NPR. 1000.0 from Hari Thapa in your eSewa account.',
    'in 1000 Hari Thapa',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Fonepay Payment',
    'Your transaction of Rs. 90.0 for Fonepay Payment has failed.',
    'failed',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Offer',
    'Get 10% cashback up to Rs. 100 on your next recharge!',
    'offer',
  ),
  (
    'INR',
    _esewa,
    'eSewa',
    'Send Money',
    'You have successfully transferred Rs. 320.0 to Sita Sharma.',
    'foreign',
  ),
  // Google Wallet: the title is the shop.
  (
    'NPR',
    _wallet,
    'Google Wallet',
    'Himal Mart',
    'NPR 1,399 with Meezan Bank',
    'out 1399 Himal Mart',
  ),
  (
    'USD',
    _wallet,
    'Google Wallet',
    'Corner Cafe',
    r'$4.75 with Visa ••1234',
    'out 4.75 Corner Cafe',
  ),
  (
    'EUR',
    _wallet,
    'Google Wallet',
    'Bäckerei Nord',
    '€3,40 with Mastercard ••9911',
    'out 3.4 Bäckerei Nord',
  ),
  (
    'NPR',
    _wallet,
    'Google Wallet',
    'Himal Mart',
    'PKR 1,399 with Meezan Bank',
    'foreign',
  ),
  // eSewa greets and signs its messages.
  (
    'NPR',
    _esewa,
    'eSewa',
    'Fonepay Payment',
    'Dear Sita,\r\nYour transaction of Rs. 90.0 for Fonepay Payment has been successfully completed.\r\nThank you.\r\neSewa.',
    'out 90 -',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Send Money',
    'Dear Sita Sharma,\r\nYou have successfully transferred Rs. 320.0 to Hari Thapa.\r\nThank you.\r\neSewa.',
    'out 320 Hari Thapa',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Hari Thapa',
    'Dear Sita,\nYou have received NPR. 1000.0 from Hari Thapa in your eSewa account.\nThank you.\neSewa.',
    'in 1000 Hari Thapa',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Bank Withdraw',
    'Dear Sita,\r\nYour transaction of Rs. 100.0 for Bank Withdraw has been successfully completed.\r\nThank you.\r\neSewa.',
    'own out 100',
  ),
  (
    'NPR',
    _esewa,
    'eSewa',
    'Download completed!',
    'eSewa_My_QR_2026-01-02_10:11:12.jpg',
    'none',
  ),
  // A greeting is nobody's name, and money right after one still counts.
  (
    'NPR',
    'com.khalti',
    'Khalti',
    'Payment',
    'Hi Sita, you paid Rs 450 to Momo Ghar.',
    'out 450 Momo Ghar',
  ),
  (
    'NPR',
    'np.bank',
    'Test Bank',
    'Alert',
    'Dear Customer, NPR 2,500.00 debited from your A/C ##1234.',
    'out 2500',
  ),
  // Nepal.
  (
    'NPR',
    'com.khalti',
    'Khalti',
    'Payment',
    'You paid Rs 450 to Momo Ghar.',
    'out 450 Momo Ghar',
  ),
  ('NPR', 'com.khalti', 'Khalti', 'भुक्तानी', 'रू ५०० भुक्तानी भयो', 'ask 500'),
  (
    'NPR',
    'np.bank',
    'Test Bank',
    'Alert',
    'NPR 2,500.00 debited from your A/C ##1234.',
    'out 2500',
  ),
  (
    'NPR',
    'np.bank',
    'Test Bank',
    'Alert',
    'Your available balance is NPR 52,300.00.',
    'none',
  ),
  (
    'NPR',
    'np.bank',
    'Test Bank',
    'Security',
    '482911 is your OTP for a payment of NPR 500.',
    'code',
  ),
  (
    'NPR',
    'np.bank',
    'Test Bank',
    'Alert',
    'NPR 700 will be debited from your account tomorrow.',
    'request',
  ),
  // India.
  (
    'INR',
    'net.one97.paytm',
    'Paytm',
    'Paid',
    'You paid ₹1,00,000 to Ravi Traders',
    'out 100000 Ravi Traders',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Money received',
    'Priya Nair has sent ₹250 to you',
    'in 250',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Request',
    'Karan has requested ₹900 from you',
    'request',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Cashback',
    'Congratulations! Win up to ₹500 cashback',
    'offer',
  ),
  (
    'INR',
    'net.one97.paytm',
    'Paytm',
    'Refund',
    'Rs.199 refunded to your wallet for order 5521',
    'in 199',
  ),
  (
    'INR',
    'net.one97.paytm',
    'Paytm',
    'Payment failed',
    '₹340 payment to Ravi Traders failed',
    'failed',
  ),
  (
    'INR',
    'net.one97.paytm',
    'Paytm',
    'Paytm',
    'Sensitive notification content hidden',
    'none',
  ),
  // Europe.
  (
    'EUR',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    'You paid Starbucks €4.80',
    'out 4.8 Starbucks',
  ),
  (
    'EUR',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    'Anna paid you €50',
    'in 50 Anna',
  ),
  (
    'EUR',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    'Anna has requested €20 from you',
    'request',
  ),
  (
    'EUR',
    'com.revolut.revolut',
    'Revolut',
    'Rewe',
    '€12,80 bei Rewe',
    'ask 12.8',
  ),
  (
    'EUR',
    'com.revolut.revolut',
    'Revolut',
    'Revolut',
    'Πληρωμή 12,80 EUR στο Kafeneio',
    'ask 12.8',
  ),
  (
    'EUR',
    'com.revolut.revolut',
    'Revolut',
    'Revolut',
    'Compra de 1.234,50 € en Mercado Sol. Saldo 900,00 €',
    'ask 1234.5',
  ),
  (
    'EUR',
    'com.revolut.revolut',
    'Revolut',
    'Zahlung',
    'Sie haben 1 000,50 € an Jonas gesendet',
    'ask 1000.5',
  ),
  (
    'EUR',
    'com.revolut.revolut',
    'Revolut',
    'Balance',
    'Your balance is €500.00',
    'none',
  ),
  (
    'GBP',
    'de.bank',
    'Monzo',
    'Monzo',
    'You spent £12.40 at Tesco',
    'out 12.4 Tesco',
  ),
  (
    'GBP',
    'de.bank',
    'Monzo',
    'Monzo',
    'Payment from Tom Hale £30.00',
    'ask 30',
  ),
  (
    'GBP',
    'de.bank',
    'Monzo',
    'Monzo',
    'Your payment of £8.00 was declined',
    'failed',
  ),
  // US, Australia, Canada.
  ('USD', 'com.venmo', 'Venmo', 'Venmo', r'Anna sent you $5', 'in 5 Anna'),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'You sent $18.50 to Mike Ross',
    'out 18.5 Mike Ross',
  ),
  ('USD', 'com.venmo', 'Venmo', 'Venmo', r'You got $5 from Lena', 'in 5 Lena'),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'Mike sent you a request for $12',
    'request',
  ),
  ('USD', 'com.venmo', 'Venmo', 'Venmo', r'Lena paid $9.00 for pizza', 'ask 9'),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'You transferred $50.00 to your bank',
    'own out 50',
  ),
  (
    'USD',
    'com.squareup.cash',
    'Cash App',
    'Cash App',
    r'Payment to Blue Bottle of $6.25',
    'out 6.25 Blue Bottle',
  ),
  (
    'USD',
    'com.squareup.cash',
    'Cash App',
    'Cash App',
    r'You sent A$20 to Kim',
    'foreign',
  ),
  (
    'AUD',
    'au.bank',
    'CommBank',
    'CommBank',
    r'You paid $33.00 to Harbour Fish',
    'out 33 Harbour Fish',
  ),
  (
    'AUD',
    'au.bank',
    'CommBank',
    'CommBank',
    r'You paid A$7.50 to Kim',
    'out 7.5 Kim',
  ),
  (
    'CAD',
    'ca.bank',
    'Test Bank',
    'Alert',
    r'You spent C$14.99 at Maple Books',
    'out 14.99 Maple Books',
  ),
  (
    'CAD',
    'ca.bank',
    'Test Bank',
    'Alert',
    r'You spent US$14.99 at Maple Books',
    'foreign',
  ),
  // Gulf, Japan, China.
  (
    'AED',
    'ae.bank',
    'Test Bank',
    'Card',
    'AED 25 spent on your card at Corniche Mart',
    'out 25 Corniche Mart',
  ),
  (
    'JPY',
    'jp.pay',
    'Suica',
    'Suica',
    'You paid ¥1,200 at Lawson',
    'out 1200 Lawson',
  ),
  (
    'CNY',
    'cn.pay',
    'Alipay',
    'Alipay',
    'You paid ¥36.50 to Noodle House',
    'out 36.5 Noodle House',
  ),
  // A bank named as where the money came from or went is not own money.
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Payment',
    '₹500 paid to Ravi Traders from your HDFC Bank account',
    'out 500 Ravi Traders',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Payment successful',
    'Paid ₹500 to Ravi Traders from your bank account',
    'out 500 Ravi Traders',
  ),
  (
    'INR',
    'com.google.android.apps.nbu.paisa.user',
    'Google Pay',
    'Priya Nair paid you ₹250',
    'Money sent to your SBI Bank account',
    'in 250 Priya Nair',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Money received',
    'Received ₹250 from Priya Nair in your bank account',
    'in 250 Priya Nair',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Money received',
    '₹250 from Priya Nair credited to your bank account',
    'in 250 Priya Nair',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Refund',
    '₹250 refund from Flipkart credited to your bank account',
    'in 250 Flipkart',
  ),
  (
    'USD',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    r'You paid Spotify $5.00 from your bank account',
    'out 5 Spotify',
  ),
  (
    'INR',
    'net.one97.paytm',
    'Paytm',
    'Wallet',
    '₹500 added to your wallet from your bank',
    'own in 500',
  ),
  (
    'NPR',
    'com.khalti',
    'Khalti',
    'Load',
    'Rs 1,000 loaded from your bank',
    'own in 1000',
  ),
  (
    'NPR',
    'com.khalti',
    'Khalti',
    'Bank Transfer',
    'You have transferred Rs 1,000 to your bank account',
    'own out 1000',
  ),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'Your transfer of $50.00 to your bank is complete',
    'own out 50',
  ),
  ('USD', 'com.venmo', 'Venmo', 'Venmo', r'You earned $2.00 cashback', 'ask 2'),
  ('GBP', 'de.bank', 'Monzo', 'Monzo', '£4.20 at Pret', 'ask 4.2 Pret'),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Transfer',
    '₹500 transferred from your bank account to Ravi Traders',
    'out 500 Ravi Traders',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    'Transfer',
    '₹500 sent to Ravi Traders from your HDFC Bank a/c',
    'out 500 Ravi Traders',
  ),
  // Money in other currencies.
  (
    'NPR',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    r'You paid Spotify $5.00',
    'foreign',
  ),
  (
    'EUR',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    'You paid BDT 500 to Rahim',
    'foreign',
  ),
  (
    'USD',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    'You received ₦5,000 from Ada',
    'foreign',
  ),
  (
    'GBP',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    'Rs 900 sent to you by Ali',
    'foreign',
  ),
  // Hard ones: better asked or left than guessed.
  (
    'INR',
    'net.one97.paytm',
    'Paytm',
    'Deals',
    'Flat ₹100 off on your first ride',
    'offer',
  ),
  (
    'INR',
    'net.one97.paytm',
    'Paytm',
    'Loan',
    'Get a loan of Rs 1.5 lakh today',
    'none',
  ),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'Lena received $40 from you',
    'out 40',
  ),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'Approve your payment of $80 to QuickShip?',
    'request',
  ),
  (
    'EUR',
    'com.revolut.revolut',
    'Revolut',
    'Salary',
    'Your salary of €2,000 will be credited on Friday',
    'request',
  ),
  (
    'EUR',
    'com.revolut.revolut',
    'Revolut',
    'Order',
    'Order 12 is on its way. Total €18.00',
    'request',
  ),
  (
    'USD',
    'us.shop',
    'Shop App',
    'Shop App',
    r'Payment received. Thanks for your $25.00',
    'ask 25',
  ),
  (
    'NPR',
    'np.pay',
    'Test Pay',
    'Success',
    'Payment of Rs 500 to Daraz was successful.',
    'out 500 Daraz',
  ),
  (
    'NPR',
    'np.pay',
    'Test Pay',
    'Payment',
    'Payment of Rs 500 received by Daraz',
    'out 500',
  ),
  ('USD', 'com.venmo', 'Venmo', 'Venmo', r'Lena charged you $12.00', 'ask 12'),
  ('USD', 'com.venmo', 'Venmo', 'Venmo', r'You charged Lena $12.00', 'ask 12'),
  (
    'USD',
    'us.bank',
    'Test Bank',
    'Card',
    r'Your statement is ready. Minimum payment $35.00',
    'request',
  ),
  (
    'NPR',
    'com.khalti',
    'Khalti',
    'Reward',
    'You have got Rs. 50 reward points',
    'offer',
  ),
  (
    'EUR',
    'fr.bank',
    'Banque',
    'Paiement',
    'Paiement de 15,90 € chez Carrefour refusé',
    'failed',
  ),
  (
    'EUR',
    'com.paypal.android.p2pmobile',
    'PayPal',
    'PayPal',
    'Anna Schmidt hat dir 20,00 € gesendet',
    'ask 20',
  ),
  (
    'NPR',
    'np.pay',
    'Test Pay',
    'Fund',
    'Fund of Rs. 200 transferred to 9800000001',
    'out 200',
  ),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'You were paid back $5.00 by Lena',
    'in 5',
  ),
  (
    'USD',
    'com.venmo',
    'Venmo',
    'Venmo',
    r'Your $5.00 payment to Anna was returned',
    'ask 5',
  ),
  ('USD', 'com.venmo', 'Venmo', 'Venmo', r'$12.00 sent by Lena', 'ask 12'),
  // A date or a time right after the amount is no part of it.
  (
    'NPR',
    'com.example.bank',
    'My Bank',
    '',
    'Dear SITA,##001 debited NPR 4,300.00 15/06/2026 12:53:44,77345/12331',
    'out 4300',
  ),
  (
    'NPR',
    'com.example.bank',
    'My Bank',
    '',
    '##001 credited NPR 2,500.00 04/04/2026 10:10:10',
    'in 2500',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Ac XX0042 debited by ₹360.00,01-02-2026 11:00:00 thru Debitcard',
    'out 360',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Rs.1,25,000.00 credited to your a/c XX11',
    'in 125000',
  ),
  (
    'EUR',
    'com.example.bank',
    'My Bank',
    '',
    'Carte: vous avez payé, you paid 1 234,50 € to Boulangerie',
    'out 1234.5 Boulangerie',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Rs. 7.000 debited from your A/c XX12',
    'out 7',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Your a/c XX1234 has been debited with Rs..75 by Transfer. Avl Bal in your A/c is Rs.3,110.20',
    'out 0.75',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'Location: Himal Online Store, Account:0123, Amount(Approx.):14.50 USD, Time:17:39',
    'ask 14.5',
  ),
  (
    'EUR',
    'com.example.bank',
    'My Bank',
    '',
    '1 neuer Kartenumsatz: SUPERMARKT: -38,20 EUR',
    'ask 38.2',
  ),
  // What a card was used for.
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'You made a \$8.25 transaction with BLUE TACO 7404 on Mar 17',
    'out 8.25',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'Alert: A \$3.10 transaction was made at CORNER FUEL on card ending in 1234.',
    'out 3.1 Corner Fuel',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'Transaction for \$19.15 was approved on debit card 1234 at Whole Grain Market at 08:19 PM',
    'out 19.15 Whole Grain Market',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'A transaction of \$25.00 at PAPER LANE on February 21, 2026. No action needed.',
    'out 25 Paper Lane',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Thank you for using your Debit Card XX71 at OAK FURNITURE for INR 49.00 on 12-04-26',
    'out 49 Oak Furniture',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'Your Card ending with 1234 has been used at STREAMBOX for USD 9.99',
    'out 9.99 Streambox',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Your credit card transaction of RS. 1500 on bookbarn is successful.',
    'out 1500',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'A refund transaction of \$25.00 at PAPER LANE was credited',
    'in 25',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'Your \$12.00 transaction at PAPER LANE was declined',
    'failed',
  ),
  (
    'AED',
    'com.example.bank',
    'My Bank',
    '',
    'Card Purchase\nCard Ending: 1111\nAt: PALM CINEMA, DUBAI\nAmount: AED 123.00\nAvailable Balance: AED 12,345.67',
    'out 123 Palm Cinema',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'INR 500.00 spent using Bank Card XX56 on 06-Sep-26 on Tiffinly. Avl Limit: INR 1,50,000.00',
    'out 500 Tiffinly',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Your account has been debited with Rs 59.00 towards Streamly for AutoPay',
    'out 59 Streamly',
  ),
  (
    'INR',
    'com.phonepe.app',
    'PhonePe',
    '',
    "You've paid Rs.14.36 via PhonePe wallet for SITA KIRANA STORE. Not you? Call us. Remaining balance: Rs.30.00. To top-up click the link",
    'out 14.36 Sita Kirana Store',
  ),
  // Whose side it was.
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Acct XX051 debited for Rs 180.00 on 10-Nov-26; GREEN HOTEL credited. UPI:5680',
    'out 180 Green Hotel',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Green Fund Trust has received Rs 21.00 from your A/c 7990',
    'out 21',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Your NEFT transaction 0672 for INR 1,500.00 has been credited to the A/c XX56 of GITA RAI',
    'out 1500',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Payment of Rs.5000 has been successfully credited towards your Example Credit Card.',
    'ask 5000',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'USD 79.00 have been paid at Lantern Software using Debit Card no. 53',
    'out 79 Lantern Software',
  ),
  (
    'GBP',
    'com.example.bank',
    'My Bank',
    '',
    "£0.40 just landed in Test's Account from Jane Roe",
    'in 0.4 Jane Roe',
  ),
  (
    'GBP',
    'com.example.bank',
    'My Bank',
    '',
    'You earned £0.24 interest on uninvested cash!',
    'in 0.24',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Dr INR 290.00 from A/c X7661 on 05-MAY-2026',
    'out 290',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'A/c*1234 Dr Rs166.00 on 15-11-26',
    'out 166',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'A/c XX123 Cr INR 2,500.00 on 30/11/26 from TEST EMPLOYER; NEFT',
    'in 2500 Test Employer',
  ),
  // A footer is nobody, and a bill or a limit is no payment.
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'Your a/c XX847 is debited for Rs 320 on 11-07-26. If not done by you, forward this from registered mobile to 9264',
    'out 320 -',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'A debit of \$100.00 on account 01 was posted. Reply STOP to stop all texts.',
    'out 100 -',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'You have a new Postpaid bill with account no. XX for Rs. 850.00 due by 22-Nov-2026.',
    'request',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'E-mandate registered successfully for STREAMSUB for a maximum of Rs.15,000.00',
    'request',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'You have received a collect request of Rs. 500 from ravi on the app. Approve or decline.',
    'request',
  ),
  (
    'INR',
    'com.example.bank',
    'My Bank',
    '',
    'AutoPay for STREAMSUB from a/c XX27 for Rs. 199 is revoked.',
    'request',
  ),
  (
    'USD',
    'com.example.bank',
    'My Bank',
    '',
    'Your credit card has been used for a purchase.\nAmount: USD 58\nLocation: PAPER LANE\nKeep using your card to enjoy unique benefits.',
    'out 58 Paper Lane',
  ),
];

SmsReading _readOf(_Sample s) => readNotice(
  id: 'n1',
  package: s.$2,
  label: s.$3,
  title: s.$4,
  text: s.$5,
  dateMs: DateTime(2026, 12, 30, 12).millisecondsSinceEpoch,
  currency: s.$1,
);

/// Null when [s] reads as expected, else what came out.
String? _wrong(_Sample s) {
  final r = _readOf(s);
  final c = r.candidate;
  final got = r.leftOut != null
      ? (r.leftOut == LeftOut.otherCurrency ? 'foreign' : r.leftOut!.name)
      : c == null
      ? 'none'
      : '${c.own ? 'own ' : ''}'
            '${c.askWay
                ? 'ask'
                : c.isIncome
                ? 'in'
                : 'out'} '
            '${c.amount == c.amount.roundToDouble() ? c.amount.round() : c.amount}';
  final parts = s.$6.split(' ');
  final length = parts.first == 'own'
      ? 3
      : parts.length == 1
      ? 1
      : 2;
  final merchant = parts.skip(length).join(' ');
  final ok =
      got == parts.take(length).join(' ') &&
      (merchant.isEmpty || c?.merchant == (merchant == '-' ? '' : merchant));
  return ok ? null : '${s.$1} "${s.$5}" want ${s.$6}, got $got ${c?.merchant}';
}

void main() {
  test('the sample table', () {
    expect([for (final s in _samples) ?_wrong(s)], isEmpty);
  });

  test('a candidate carries the original text, the app and its name', () {
    final c = _readOf(_samples[1]).candidate!;
    expect(c.id, 'n1');
    expect(c.sender, _esewa);
    expect(c.source, 'eSewa');
    expect(c.body, 'Send Money\n${_samples[1].$5}');
    expect(c.mode, 'ewallet');
    final bare = readNotice(
      id: 'n2',
      package: 'np.bank',
      label: 'Test Bank',
      title: 'Test Bank',
      text: 'NPR 10 debited from your A/C ##1234.',
      dateMs: 0,
      currency: 'NPR',
    ).candidate!;
    expect(bare.body, 'NPR 10 debited from your A/C ##1234.');
    expect(bare.mode, 'bank');
  });

  test('Google Wallet pays by card', () {
    expect(_readOf(_samples[7]).candidate!.mode, 'card');
  });

  test('a direction nobody knows is not clear', () {
    final c = _readOf(('EUR', 'x.y', 'App', 'Info', '€12,80 bei Rewe', ''))
        .candidate!;
    expect(c.askWay, isTrue);
    expect(c.clear, isFalse);
  });

  test('two different sums stay unclear once answered', () {
    final c = _readOf((
      'EUR',
      'x.y',
      'App',
      'Info',
      '€12,80 von €40,00 bei Rewe',
      '',
    )).candidate!;
    expect(c.askWay, isTrue);
    expect(c.answered(false).clear, isFalse);
    final one = _readOf(('EUR', 'x.y', 'App', 'Info', '€12,80 bei Rewe', ''))
        .candidate!;
    expect(one.answered(true).clear, isTrue);
    expect(one.answered(true).isIncome, isTrue);
    expect(one.answered(true).askWay, isFalse);
  });

  test('the app itself is never the merchant', () {
    final c = _readOf((
      'USD',
      'com.google.android.apps.nbu.paisa.user',
      'Google Pay',
      'Google Pay',
      r'You paid $4.00 to Google Pay',
      '',
    )).candidate!;
    expect(c.merchant, '');
  });

  test('a notice survives the trip from the phone', () {
    const n = AppNotice(
      id: 'a',
      package: _esewa,
      label: 'eSewa',
      title: 't',
      text: 'x',
      dateMs: 5,
    );
    expect(
      AppNotice.fromMap(const {
        'id': 'a',
        'package': _esewa,
        'label': 'eSewa',
        'title': 't',
        'text': 'x',
        'dateMs': 5,
      }),
      n,
    );
  });
}
