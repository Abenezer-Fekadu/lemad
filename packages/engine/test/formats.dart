/// Real formats, with invented people and numbers: sender, message, and what has to be read from it, as
/// flow, kind, amount, charges, balance, account, name, reference.
const formats = <(String, String, (String, String, num, num, num?, String?, String?, String?))>[
  // CBE
  (
    'CBE',
    'Dear Mekdes your Account 1*****3308 has been Credited with ETB 15,000.00 from Zenith Coffee Export, on 01/10/2026 at 08:00:10 with Ref No FT26274XYZ98 Your Current Balance is ETB 23,430.55. Thank you for Banking with CBE! https://apps.cbe.com.et:100/?id=FT26274XYZ9812343308',
    ('in', 'transfer', 15000, 0, 23430.55, '3308', 'Zenith Coffee Export', 'FT26274XYZ98'),
  ),
  (
    'CBE',
    'Dear Mr Mekdes your Account 1********3308 has been credited with ETB 10. Your Current Balance is ETB 2295.16. Thank you for Banking with CBE!',
    ('in', 'transfer', 10, 0, 2295.16, '3308', null, null),
  ),
  (
    'CBE',
    'Dear Mr Mekdes your Account 1********3308 has been credited by LUCY INSURANCE COMPANY S.C (SIC) with ETB 1200.00. Your Current Balance is ETB 1250.50. Thank you for Banking with CBE! for Reciept https://apps.cbe.com.et:100/BranchReceipt/FT26271KBCDE&90613308',
    ('in', 'transfer', 1200, 0, 1250.50, '3308', 'Lucy Insurance Company S.C', 'FT26271KBCDE'),
  ),
  (
    'CBE',
    'Dear Mekdes, You have transfered ETB 360.00 to Hiwot Taye on 22/03/2026 at 19:22:01 from your account 1*********3308. Your account has been debited with a S.charge of ETB 0.50 and VAT(15%) of ETB0.08 and Disaster Fund (5%) of ETB0.03, with a total of ETB 360.61. Your Current Balance is ETB 18,540.88. Thank you for Banking with CBE! https://apps.cbe.com.et:100/?id=FT26081847CZ01493308',
    ('out', 'transfer', 360, .61, 18540.88, '3308', 'Hiwot Taye', 'FT26081847CZ'),
  ),
  (
    'CBE',
    'Dear Mekdes, You have transfered ETB 1,000.00 to Hiwot Taye on 22/03/2025 at 19:22:01 from your account 1*****3308. Your account has been debited with a S.charge of ETB 0.50 and  15% VAT of ETB0.08, with a total of ETB1000.58. Your Current Balance is ETB 4,100.42. Thank you for Banking with CBE! https://apps.cbe.com.et:100/?id=FT25081847CZ01493308',
    ('out', 'transfer', 1000, .58, 4100.42, '3308', 'Hiwot Taye', 'FT25081847CZ'),
  ),
  (
    'CBE',
    'Dear Mekdes Tola Bire You have successfully transferred ETB 15,000.00 from account 1********3308 to account 1********7712 (Rahel Desta W/giorgis). Service charge of ETB 3.00 and VAT(15%) of ETB 0.45 and Disaster Recovery(5%) of 0.15 with total of ETB 15,003.60. Your current balance is ETB 158,698.36. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-Qk3nXw81LmPzRt5Yab  for feedback: https://forms.gle/abc123DEF',
    ('out', 'transfer', 15000, 3.6, 158698.36, '3308', 'Rahel Desta W/giorgis', 'v2-Qk3nXw81LmPzRt5Yab'),
  ),
  // The amount already has the charges in it.
  (
    'CBE',
    'Dear Mekdes Tola Bire You have successfully transferred ETB 300.61 from account 1********3308 to account 1********7712 (Rahel Desta). Service charge of ETB 0.50 and VAT(15%) of ETB0.08 and Disaster Recovery(5%) of 0.03 with total of ETB300.61 .Your current balance is ETB119.69. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-Ak3nXw81LmPzRt5Yab',
    ('out', 'transfer', 300, .61, 119.69, '3308', 'Rahel Desta', 'v2-Ak3nXw81LmPzRt5Yab'),
  ),
  (
    'CBE',
    'Dear Mekdes Tola Bire You have received ETB 800.00 from account 1********7712 (Rahel Desta Abera) to your account 1********3308. Your current balance is ETB1,100.00. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-Bk3nXw81LmPzRt5Yab  for feedback: https://forms.gle/abc123DEF',
    ('in', 'transfer', 800, 0, 1100, '3308', 'Rahel Desta Abera', 'v2-Bk3nXw81LmPzRt5Yab'),
  ),
  (
    'CBE',
    'Dear Mekdes Tola A debit transaction of ETB 600.0. has occurred on your account 1********3308. Service charge of ETB 10.00 and VAT(15%) of ETB1.50 and Disaster Recovery(5%) of 0.50 with total of ETB612.00 .Your current balance is ETB40.00. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-Ck3nXw81LmPzRt5Yab  for feedback: https://forms.gle/abc123DEF',
    ('out', 'transfer', 600, 12, 40, '3308', null, 'v2-Ck3nXw81LmPzRt5Yab'),
  ),
  (
    'CBE',
    'Dear Mekdes Tola, an ATM withdrawal of ETB1,000.00 was made from your account 1********3308. If you authorized this transaction, no further action is required. If not, please contact the bank immediately. Service charge of ETB 5.25 and VAT(15%) of ETB0.79 and Disaster Recovery(5%) of 0.26 with total of ETB1,006.30 .Your current balance is ETB9,876.54. Thanks for Banking with CBE. https://mbreciept.cbe.com.et/v2-Dk3nXw81LmPzRt5Yab  for feedback: https://forms.gle/abc123DEF',
    ('out', 'withdrawal', 1000, 6.3, 9876.54, '3308', null, 'v2-Dk3nXw81LmPzRt5Yab'),
  ),
  (
    'CBE',
    'Dear Mr Mekdes your Account 1********3308 has been debited with ETB 40011.50 including Service charge 10.00 and VAT(15%) 1.50. Your Current Balance is ETB 9734.91. Thank you for Banking with CBE!. For feedback https://shorturl.at/auUX0',
    ('out', 'transfer', 40000, 11.5, 9734.91, '3308', null, null),
  ),
  (
    'CBE',
    'Dear Mekdes your Account 1*****3308 has been debited with ETB5,000.00. Service charge of ETB 10.00 and VAT(15%) of ETB1.50 and Disaster Fund (5%) of ETB0.50 with a total of ETB 5,012.00. Your Current Balance is ETB 18,901.49. Thank you for Banking with CBE! https://apps.cbe.com.et:100/?id=FT26163H5W1N12343308',
    ('out', 'transfer', 5000, 12, 18901.49, '3308', null, 'FT26163H5W1N'),
  ),
  (
    'CBE',
    'Dear Mekdes your Account 1*****3308 has been debited with ETB 500.00. Your Current Balance is ETB 9,000.00 Thank you for Banking with CBE! https://apps.cbe.com.et:100/?id=FT26163H5W1N12343308',
    ('out', 'transfer', 500, 0, 9000, '3308', null, 'FT26163H5W1N'),
  ),
  (
    'CBE',
    'Dear Mekdes your loan of ETB 4,950.00 has been disbursed to your account 1********3308. Disaster Response Fee(1%) of ETB 50.00 from total Loan Amount ETB 5,000.00. Your current balance is ETB 5,300.00. Thanks for Banking with CBE.',
    ('in', 'loan', 4950, 50, 5300, '3308', null, null),
  ),
  // telebirr
  (
    '127',
    'Dear Mekdes \nYou have transferred ETB 5,500.00 to Biniam Sisay (2519****1234) on 24/11/2026 20:31:20. Your transaction number is DKO1A2BC34. The service fee is  ETB 6.96 and  15% VAT on the service fee is ETB 1.04. Your current E-Money Account  balance is ETB 415.43. To download your payment information please click this link: https://transactioninfo.ethiotelecom.et/receipt/DKO1A2BC34.\n\nThank you for using telebirr\nEthio telecom',
    ('out', 'transfer', 5500, 8, 415.43, null, 'Biniam Sisay', 'DKO1A2BC34'),
  ),
  (
    '127',
    'Dear Mekdes \nYou have received ETB 500.00 from Biniam Sisay(2519****1234)  on 17/12/2026 09:39:29. Your transaction number is DLH6OFVHWM. Your current E-Money Account balance is ETB 4,027.69. \nThank you for using telebirr\nEthio telecom',
    ('in', 'transfer', 500, 0, 4027.69, null, 'Biniam Sisay', 'DLH6OFVHWM'),
  ),
  (
    '127',
    'Dear Mekdes, \nYou have received  ETB 2,000.00 by transaction number CJP6SF9U8X on 2026-10-20 13:00:00 from Bank of Abyssinia to your telebirr Account 251900111222 - Mekdes Tola. Your current balance is ETB 2,100.00. Thank you for using telebirr Ethio telecom',
    ('in', 'transfer', 2000, 0, 2100, '1222', 'Bank of Abyssinia', 'CJP6SF9U8X'),
  ),
  (
    '127',
    'Dear Mekdes You have transferred ETB 4,500.00 successfully from your telebirr account 251900111222 to Awash International Bank S C account number 013200000005678 on 24/11/2026 20:22:40. Your telebirr transaction number is DKO7AC0C10 and your bank transaction number is 111a00b00c0000zZ. The service fee is  ETB 7.83 and  15% VAT on the service fee is ETB 1.17. Your current balance is ETB 5,923.43. To download your payment information please click this link: https://transactioninfo.ethiotelecom.et/receipt/DKO7AC0C10',
    ('out', 'transfer', 4500, 9, 5923.43, '1222', 'Awash International Bank S C', 'DKO7AC0C10'),
  ),
  (
    '127',
    'Dear Mekdes \nYou have paid ETB 345.00 to HABESHA MART - BOLE BRANCH(12345) on 15/12/2026 10:20:30. Your transaction number is DLF1AB2CD3. The service fee is ETB 0.00. Your current E-Money Account balance is ETB 3,318.69.',
    ('out', 'payment', 345, 0, 3318.69, null, 'Habesha Mart - Bole Branch', 'DLF1AB2CD3'),
  ),
  (
    '127',
    'Dear Mekdes You have paid ETB 90.00 for goods purchased from 1234 - ADDIS JUICE HOUSE on 01/12/2026 10:00:00. Your transaction number is DT2AGENTJ5. Your current balance is ETB 150.00. To download your payment information please click this link: https://transactioninfo.ethiotelecom.et/receipt/DT2AGENTJ5 Thank you for using telebirr Ethio telecom',
    ('out', 'purchase', 90, 0, 150, null, 'Addis Juice House', 'DT2AGENTJ5'),
  ),
  (
    '127',
    'Dear Mekdes You have paid ETB 50.00 for package Weekly Internet Package for 500 MB purchase made for 251912345678 on 22/10/2026 07:28:00. Your transaction number is  CJK2NB5Q4T. Your current balance is ETB 1,234.50.To download your payment information please click this link: https://transactioninfo.ethiotelecom.et/receipt/CJK2NB5Q4T',
    ('out', 'airtime', 50, 0, 1234.5, null, 'Weekly Internet Package for 500 MB', 'CJK2NB5Q4T'),
  ),
  (
    '127',
    'Dear Mekdes You have recharged ETB 100.00 airtime for 912345678 on 04/10/2026 21:10:38. Your transaction number is CJM4QD7S6V. Your current  balance is  ETB 300.00. To download your payment information please click this link: https://transactioninfo.ethiotelecom.et/receipt/CJM4QD7S6V Thank you for using telebirr Ethio telecom',
    ('out', 'airtime', 100, 0, 300, null, null, 'CJM4QD7S6V'),
  ),
  (
    '127',
    'Dear Mekdes You have paid ETB 646.33 to Ethiopian Electric Utility with Payment number 100000000001 on 14/11/2025 13:16:18. The service fee is  ETB 2.00 and  15% VAT on the service fee is ETB 0.30. Your transaction number is CKE35ZVKQ1 Your current telebirr balance is ETB 7,471.80.',
    ('out', 'payment', 646.33, 2.3, 7471.8, null, 'Ethiopian Electric Utility', 'CKE35ZVKQ1'),
  ),
  (
    '127',
    'Dear Mekdes You have paid  for Parking Payment  ETB 40.00 to 5471 - Addis Ababa Traffic Management Authority Parking Service; with Payment reference number PT672355 on 24/05/2026 21:54:06. The service fee is  ETB 0.20 and  15% VAT on the service fee is ETB 0.03. Your transaction number is DEO0ABCDEF',
    ('out', 'payment', 40, .23, null, null, 'Addis Ababa Traffic Management Authority Parking Service', 'DEO0ABCDEF'),
  ),
  (
    '127',
    'Dear Mekdes Your telebirr account 251900111222 has been debited with ETB 600.00 on 09/07/2025 09:05:42 at telebirr Agent 271404. Your transaction number is CG94EQ7R96. The service fee is  ETB 8.00 and  15% VAT on the service fee is ETB 1.20. Your current Account balance is ETB 68.33.',
    ('out', 'withdrawal', 600, 9.2, 68.33, '1222', 'telebirr Agent', 'CG94EQ7R96'),
  ),
  (
    '127',
    'Dear Mekdes Your telebirr account  251900111222 has been credited with ETB 7,000.00 on 01/12/2026 10:00:00 via telebirr agent 123456. Your transaction number is DKB22CDE33. Your current balance is ETB 7,506.74.',
    ('in', 'deposit', 7000, 0, 7506.74, '1222', null, 'DKB22CDE33'),
  ),
  (
    '127',
    'Dear Mekdes You have successfully deposited ETB 300.00 to your Saving Account on 18/09/2024 19:26:59. Your telebirr transaction number is BII6M6VBTW. Your current Saving balance is ETB 300.00 and Your current telebirr Account balance is ETB 448.24.',
    ('out', 'savings', 300, 0, 448.24, null, null, 'BII6M6VBTW'),
  ),
  (
    '127',
    'Dear Mekdes You have successfully Withdraw ETB 50.00 from your saving account on 16/03/2024 16:05:10. Your transaction number is BCG9ESNJGT. Your current saving balance is ETB 6110.00 and Your current e-money account balance is ETB 76.38.',
    ('in', 'savings', 50, 0, 76.38, null, null, 'BCG9ESNJGT'),
  ),
  // Bank of Abyssinia
  (
    'BOA',
    'Dear Mekdes, your account 1*44 was credited with ETB 3,700.00 by Yared Kebede. Available Balance: ETB 13,842.20. Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26163H5W1N34144 Link your Fayda: https://cs.bankofabyssinia.com/fayda_connect For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia.',
    ('in', 'transfer', 3700, 0, 13842.2, '44', 'Yared Kebede', 'FT26163H5W1N'),
  ),
  (
    'BOA',
    'Dear Mekdes, your account 1*44 was debited with ETB 300.00. Available Balance: ETB 13,542.20. Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26163H5W1N34144 Link your Fayda: https://cs.bankofabyssinia.com/fayda_connect For help, call 8397 (24/7 Toll-Free). Bank of Abyssinia.',
    ('out', 'transfer', 300, 0, 13542.2, '44', null, 'FT26163H5W1N'),
  ),
  (
    'BOA',
    'Dear Mekdes, your account 1*44 was debited with ETB 5.75 for the Mobile Banking Monthly Maintenance Fee, including 15% VAT and 5% Disaster Fund. Available balance: ETB 994.25. Receipt: https://cs.bankofabyssinia.com/slip/?trx=FT26163H5W1N34144 For help, call 8397. Bank of Abyssinia.',
    ('out', 'fee', 5.75, 0, 994.25, '44', 'Mobile Banking Monthly Maintenance Fee', 'FT26163H5W1N'),
  ),
  // Awash
  (
    'Awash Bank',
    'Dear Customer, You have sent ETB 5,000 To (01320123456700) - Yared Kebede by Transaction ID: 261012214507123 charge- 2.00 VAT- 0.30 EDRRF 0.50 ETB Date 2026-12-10 10:00:00 . Your Available Balance is 10,250.75. Download the receipt by link https://awashpay.awashbank.com:8080/-2KF2K8A3SK. Alert: Awash Bank will never ask for your PIN, password, or OTP. Do not share your confidential information with anyone.',
    ('out', 'transfer', 5000, 2.8, 10250.75, null, 'Yared Kebede', '261012214507123'),
  ),
  (
    'Awash Bank',
    'Dear Customer, ETB 12,000 has been credited to your account from Yared Kebede on : 2026-12-10 10:00:00  with Txn ID: 261012214507124 . Your available balance is now ETB 15,250.75. Receipt  Link: https://awashpay.awashbank.com:8080/-ABC. Contact center  8980.  Alert: Awash Bank will never ask for your PIN, password, or OTP.',
    ('in', 'transfer', 12000, 0, 15250.75, null, 'Yared Kebede', '261012214507124'),
  ),
  (
    'Awash Bank',
    'Dear Customer; Telebirr Transfer of 1,000.00 ETB to Yared Kebede  - 251911222333 from 013200000000001/BANK,  Reason- Pay, Charge 5.00 VAT: 0.75 EDDRF 0.25 ETB. Your Balance is  ETB 11,520.48 . Receipt Link: https://awashpay.awashbank.com:8225/-2KF3XQJIA3-5CWIEV. Contact Center 8980.',
    ('out', 'transfer', 1000, 6, 11520.48, '0001', 'Yared Kebede', '2KF3XQJIA3-5CWIEV'),
  ),
  (
    'Awash Bank',
    'Dear Customer , You have transferred to other bank ETB  1,500  To 1000000000001 (YARED KEBEDE) In Commercial Bank of Ethiopia with charge of 9.00 VAT: 1.35  EDDRF 0.45 ETB. Your available Balance is  ETB 21,856.00. Receipt Link: https://awashpay.awashbank.com:8225/-2KF2K8A3SK-5BU91M.',
    ('out', 'transfer', 1500, 10.8, 21856, null, 'Yared Kebede', '2KF2K8A3SK-5BU91M'),
  ),
  (
    'Awash Bank',
    'Dear Customer, your Account 01320xxxxx6700 has been Credited with ETB 2,500.00 on 2026-07-31 14:28:33 by YARED KEBEDE . Your balance now is ETB 9,876.54. For any complaint or enquiry, please call 8980. Awash Bank.',
    ('in', 'transfer', 2500, 0, 9876.54, '6700', 'Yared Kebede', null),
  ),
  // Dashen
  (
    'Dashen Bank',
    "Dear Customer, your account '5387*****9011' is debited with ETB 1,250.00 on 15/10/2026 at 04:10:28 PM. Your current balance is ETB 9,876.54. Dashen Bank - Always one step ahead!",
    ('out', 'transfer', 1250, 0, 9876.54, '9011', null, null),
  ),
  (
    'Dashen Bank',
    "Dear Customer, your account '5387*****9011' is credited with ETB 1,250.00 from YARED KEBEDE on 19/10/2026 at 12:22:25 PM. Your current balance is ETB 9,876.54. Dashen Bank - Always one step ahead!",
    ('in', 'transfer', 1250, 0, 9876.54, '9011', 'Yared Kebede', null),
  ),
  (
    'Dashen Bank',
    'Dear Customer, ETB 700.00 has been debited from your account 5387*****9011 and credited to the Telebirr account 251911222333 on 2025-12-19 at 07:58:55. A service fee of ETB 10 and VAT of ETB 1.5 have been applied Your current balance is ETB 9,876.54. Thank you for using the Dashen Super App! https://receipt.dashensuperapp.com/receipt/387TBTL2535300AB',
    ('out', 'transfer', 700, 11.5, 9876.54, '9011', 'Telebirr', '387TBTL2535300AB'),
  ),
  // M-PESA and CBE Birr
  (
    'M-PESA',
    'Dear Mekdes, you have received 100.00 Birr from Yared Kebede Alemu-251707***996 on 28/6/25 at 11:28 AM. Transaction number TFS1WVA0AX. Your current  M-PESA balance is 100.00 Birr.',
    ('in', 'transfer', 100, 0, 100, null, 'Yared Kebede Alemu', 'TFS1WVA0AX'),
  ),
  (
    'M-PESA',
    'Dear Mekdes, you have sent 2,353.00 Birr to Commercial Bank of Ethiopia on 28/6/26 at 9:15 PM. Transaction number UFS08HMUXK. Transaction Fee 2.35 Birr. Your new M-PESA balance is 177,728.39 Birr.',
    ('out', 'transfer', 2353, 2.35, 177728.39, null, 'Commercial Bank of Ethiopia', 'UFS08HMUXK'),
  ),
  (
    'M-PESA',
    'Dear Mekdes, you have paid 490.00 Birr to 50045 - Addis Cafe on 28/6/26 at 9:15 PM. Transaction number UFS08HMUXL. Transaction Fee 0.00 Birr. Your M-PESA balance is 1,143.53 Birr.',
    ('out', 'payment', 490, 0, 1143.53, null, 'Addis Cafe', 'UFS08HMUXL'),
  ),
  (
    'CBEBirr',
    'Dear MEKDES, you received 600.00Br. from 251900000000 - yared kebede on 10/07/25 19:21,Txn ID CGA8QHQB8K.Your CBE Birr account balance is 621.87Br. Thank you!',
    ('in', 'transfer', 600, 0, 621.87, null, 'Yared Kebede', 'CGA8QHQB8K'),
  ),
  (
    'CBEBirr',
    'Dear MEKDES, you paid 692.04Br. to 232320 - Abay Payment Technology s.c on 02/08/25 11:55,Txn ID CH29RIVKBR.Your CBE Birr account balance is 44.20Br. Thank you!',
    ('out', 'payment', 692.04, 0, 44.2, null, 'Abay Payment Technology s.c', 'CH29RIVKBR'),
  ),
  (
    'CBEBirr',
    'Dear mekdes, you have withdrawn 200.00Br. from CBE ATM on 24/05/26 14:21,Txn ID DEO1ABCDEF. You have paid 0.15Br. for 5% Disaster Risk Response Fund & 15% Tax and Services Charge 0.70Br.. Your CBE Birr account balance is 99.15Br.Thank You!',
    ('out', 'withdrawal', 200, .85, 99.15, null, 'CBE ATM', 'DEO1ABCDEF'),
  ),
  // Zemen and Wegagen
  (
    'Zemen Bank',
    'Dear Customer, Your account (103*****1025) has been debited with Birr 450.00 for a POS purchase transaction at SHEGER MART/BOLE on 27-Aug-2025. Your transaction reference number is 523912345678. Your available balance is Birr 9,876.54. For further assistance, please call 6500. To download your payment information click this link https://share.zemenbank.com/rt/523912345678/pdf Thank you for banking with Zemen Bank',
    ('out', 'purchase', 450, 0, 9876.54, '1025', 'Sheger Mart/bole', '523912345678'),
  ),
  (
    'Zemen Bank',
    'Dear Customer your account 103*****1025 has been debited with ETB 2,000.00 to Yared Kebede (1000222233334), COMMERCIAL BANK OF ETHIOPIA with reference 103FTRQ252580012 on 15-Sep-2025. Your Current Balance is ETB 7,876.54. To download your payment information click this link https://share.zemenbank.com/ft/103FTRQ252580012/pdf Thank you for banking with Zemen Bank',
    ('out', 'transfer', 2000, 0, 7876.54, '1025', 'Yared Kebede', '103FTRQ252580012'),
  ),
  (
    'Wegagen Bank',
    'Dear MEKDES, A Withdrawal of ETB 500.00 has been made from your account number 0820*****0101 on 07 Jul, 2026 at 07:22 PM. Service charge of .72 and VAT(15%) of .11 with a total of 500.83 Your current balance is ETB 1,499.17. Thank you for choosing Wegagen Bank. For more information, contact our customer support toll free number 866. https://transinfo.wegagenbanksc.com.et:8183/?id=FT26188ABCDE',
    ('out', 'withdrawal', 500, .83, 1499.17, '0101', null, 'FT26188ABCDE'),
  ),
];

/// Messages of banks that are about no transaction.
const others = <(String, String)>[
  ('127', 'Dear Customer, your one time password (OTP) is 482913. Do not share it with anyone.'),
  ('CBE', 'Dear Customer, your transfer of ETB 300.00 failed due to insufficient balance.'),
  (
    '127',
    'Sorry, You have insufficient balance for the requested transaction. Your account balance is ETB 0.00. Please deposit additional amount and try again.',
  ),
  (
    '127',
    'Dear Mekdes, Your outstanding credit balance is ETB 1033.00 on 25/02/2026. Please deposit to your wallet account and pay your credit within the remaining 3 days to avoid the penalty fee.',
  ),
  (
    '127',
    'Your account has been debited with ETB 500.00 for Merchant X. Transaction failed, amount will be reversed within 24 hours.',
  ),
  ('CBE', 'Dear Customer, CBE wishes you a happy new year! Use our mobile app to transfer money anytime.'),
  ('127', 'Send money to your family abroad and win up to ETB 100,000! Terms apply.'),
];
