import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/ledgr_theme.dart';

class IconMeta {
  const IconMeta(this.key, this.icon, this.label, this.keywords);
  final String key;
  final IconData icon;
  final String label;
  final String keywords;
}

/// Large searchable registry (100+ crisp Material icons) for categories, subcategories & recurring schedules.
const List<IconMeta> kIconMetaList = [
  // Food & Drink
  IconMeta('restaurant', Icons.restaurant_rounded, 'Dining', 'food dinner lunch meal eat restaurant'),
  IconMeta('local_cafe', Icons.local_cafe_rounded, 'Coffee', 'tea chai cafe coffee drink breakfast'),
  IconMeta('fastfood', Icons.fastfood_rounded, 'Fast Food', 'burger pizza snack food swiggy zomato'),
  IconMeta('local_pizza', Icons.local_pizza_rounded, 'Pizza', 'food pizza slice italian'),
  IconMeta('bakery_dining', Icons.bakery_dining_rounded, 'Bakery', 'bread cake pastry dessert sweet'),
  IconMeta('icecream', Icons.icecream_rounded, 'Dessert', 'ice cream sweet treat'),
  IconMeta('local_bar', Icons.local_bar_rounded, 'Drinks', 'bar alcohol party beer wine pub'),
  IconMeta('kitchen', Icons.kitchen_rounded, 'Cooking', 'kitchen groceries home food fridge'),
  IconMeta('shopping_cart', Icons.shopping_cart_rounded, 'Groceries', 'groceries supermarket blinkit zepto instamart'),
  IconMeta('local_grocery_store', Icons.local_grocery_store_rounded, 'Vegetables', 'veggies fruits market grocery'),

  // Transport & Travel
  IconMeta('directions_car', Icons.directions_car_rounded, 'Car', 'car drive auto transport commute'),
  IconMeta('local_taxi', Icons.local_taxi_rounded, 'Cab', 'uber ola rapido taxi cab ride'),
  IconMeta('two_wheeler', Icons.two_wheeler_rounded, 'Bike', 'bike scooter motorcycle fuel'),
  IconMeta('local_gas_station', Icons.local_gas_station_rounded, 'Fuel', 'petrol diesel gas ev fuel pump'),
  IconMeta('train', Icons.train_rounded, 'Train', 'metro rail irctc train commute'),
  IconMeta('directions_bus', Icons.directions_bus_rounded, 'Bus', 'bus transit travel public'),
  IconMeta('flight', Icons.flight_rounded, 'Flight', 'flight trip vacation airport travel airline'),
  IconMeta('hotel', Icons.hotel_rounded, 'Hotel', 'hotel stay vacation resort booking'),
  IconMeta('luggage', Icons.luggage_rounded, 'Trip', 'travel luggage holiday tour'),
  IconMeta('local_parking', Icons.local_parking_rounded, 'Parking', 'parking toll fastag car'),
  IconMeta('build', Icons.build_rounded, 'Service', 'repair maintenance car bike service mechanic'),

  // Home & Bills
  IconMeta('home', Icons.home_rounded, 'Home', 'home rent house mortgage emi flat'),
  IconMeta('apartment', Icons.apartment_rounded, 'Rent', 'apartment flat society maintenance rent'),
  IconMeta('bolt', Icons.bolt_rounded, 'Electricity', 'electricity power bill utility'),
  IconMeta('water_drop', Icons.water_drop_rounded, 'Water', 'water bill utility'),
  IconMeta('local_fire_department', Icons.local_fire_department_rounded, 'Gas', 'lpg cylinder gas bill utility'),
  IconMeta('wifi', Icons.wifi_rounded, 'Internet', 'wifi broadband fiber internet bill'),
  IconMeta('phone_android', Icons.phone_android_rounded, 'Recharge', 'mobile phone recharge airtel jio bill'),
  IconMeta('cleaning_services', Icons.cleaning_services_rounded, 'Maid', 'maid cook cleaning laundry household'),
  IconMeta('chair', Icons.chair_rounded, 'Furniture', 'furniture decor household sofa'),
  IconMeta('handyman', Icons.handyman_rounded, 'Repairs', 'plumber electrician hardware fix'),

  // Shopping & Lifestyle
  IconMeta('shopping_bag', Icons.shopping_bag_rounded, 'Shopping', 'shopping amazon flipkart myntra order'),
  IconMeta('checkroom', Icons.checkroom_rounded, 'Apparel', 'clothes fashion dress shoes apparel'),
  IconMeta('watch', Icons.watch_rounded, 'Accessories', 'watch jewelry accessories luxury'),
  IconMeta('devices', Icons.devices_rounded, 'Tech', 'gadget phone laptop electronics apple'),
  IconMeta('headphones', Icons.headphones_rounded, 'Audio', 'headphones music earbuds tech'),
  IconMeta('camera_alt', Icons.camera_alt_rounded, 'Camera', 'photo camera lens hobby'),
  IconMeta('spa', Icons.spa_rounded, 'Beauty', 'salon haircut skincare spa grooming'),
  IconMeta('content_cut', Icons.content_cut_rounded, 'Salon', 'barber haircut grooming'),
  IconMeta('card_giftcard', Icons.card_giftcard_rounded, 'Gifts', 'gift birthday wedding festival present'),
  IconMeta('celebration', Icons.celebration_rounded, 'Festival', 'diwali party festival celebration'),
  IconMeta('local_florist', Icons.local_florist_rounded, 'Pooja', 'flowers temple pooja garden'),

  // Entertainment & Subscriptions
  IconMeta('movie', Icons.movie_rounded, 'Movies', 'movie cinema theatre pvr inox entertainment'),
  IconMeta('subscriptions', Icons.subscriptions_rounded, 'Subscriptions', 'netflix spotify prime hotstar youtube'),
  IconMeta('sports_esports', Icons.sports_esports_rounded, 'Gaming', 'games ps5 steam gaming'),
  IconMeta('music_note', Icons.music_note_rounded, 'Music', 'music concert spotify'),
  IconMeta('sports_cricket', Icons.sports_cricket_rounded, 'Sports', 'cricket badminton turf sports'),
  IconMeta('menu_book', Icons.menu_book_rounded, 'Books', 'books kindle reading stationery'),

  // Health & Wellness
  IconMeta('medical_services', Icons.medical_services_rounded, 'Medical', 'doctor hospital clinic health medicine'),
  IconMeta('medication', Icons.medication_rounded, 'Medicine', 'pharmacy tablets medicine pills'),
  IconMeta('local_hospital', Icons.local_hospital_rounded, 'Hospital', 'hospital emergency checkup'),
  IconMeta('fitness_center', Icons.fitness_center_rounded, 'Gym', 'gym fitness workout protein cult'),
  IconMeta('self_improvement', Icons.self_improvement_rounded, 'Yoga', 'yoga meditation mental wellness'),
  IconMeta('favorite', Icons.favorite_rounded, 'Family', 'family love care charity donation'),
  IconMeta('child_friendly', Icons.child_friendly_rounded, 'Kids', 'baby child kids toys school'),
  IconMeta('pets', Icons.pets_rounded, 'Pets', 'dog cat vet pet food'),

  // Education & Work
  IconMeta('school', Icons.school_rounded, 'Education', 'school college tuition course exam'),
  IconMeta('work', Icons.work_rounded, 'Salary', 'salary job office work paycheck'),
  IconMeta('laptop_mac', Icons.laptop_mac_rounded, 'Freelance', 'freelance remote gig laptop'),
  IconMeta('business_center', Icons.business_center_rounded, 'Business', 'business profit client invoice'),
  IconMeta('storefront', Icons.storefront_rounded, 'Store', 'shop retail business income'),
  IconMeta('description', Icons.description_rounded, 'Documents', 'passport visa fee paperwork'),

  // Finance, Investments & Tax
  IconMeta('trending_up', Icons.trending_up_rounded, 'Invest', 'sip mutual fund stocks equity kite growth'),
  IconMeta('candlestick_chart', Icons.candlestick_chart_rounded, 'Trading', 'stocks trading equity f&o'),
  IconMeta('show_chart', Icons.show_chart_rounded, 'SIP', 'sip fund portfolio chart'),
  IconMeta('pie_chart', Icons.pie_chart_rounded, 'Portfolio', 'asset allocation mutual fund'),
  IconMeta('savings', Icons.savings_rounded, 'Savings', 'fd ppf rd deposit piggy savings'),
  IconMeta('currency_rupee', Icons.currency_rupee_rounded, 'Rupee', 'inr money cash rupee'),
  IconMeta('monetization_on', Icons.monetization_on_rounded, 'Income', 'income bonus dividend profit'),
  IconMeta('redeem', Icons.redeem_rounded, 'Cashback', 'cashback reward points discount refund'),
  IconMeta('account_balance', Icons.account_balance_rounded, 'Bank', 'bank account transfer emi loan'),
  IconMeta('credit_card', Icons.credit_card_rounded, 'Card', 'credit card bill payment'),
  IconMeta('payments', Icons.payments_rounded, 'Cash', 'cash wallet money currency'),
  IconMeta('account_balance_wallet', Icons.account_balance_wallet_rounded, 'Wallet', 'wallet upi paytm phonepe'),
  IconMeta('wallet', Icons.wallet_rounded, 'Pocket', 'wallet pocket money'),
  IconMeta('swap_horiz', Icons.swap_horiz_rounded, 'Transfer', 'transfer send move self'),
  IconMeta('receipt_long', Icons.receipt_long_rounded, 'Bill', 'receipt invoice tax bill emi'),
  IconMeta('percent', Icons.percent_rounded, 'Interest', 'interest fee charges tax gst'),
  IconMeta('shield', Icons.shield_rounded, 'Insurance', 'term health car life insurance lic'),
  IconMeta('workspace_premium', Icons.workspace_premium_rounded, 'Reward', 'bonus award trophy prize'),
  IconMeta('volunteer_activism', Icons.volunteer_activism_rounded, 'Charity', 'charity donation ngo help'),
  IconMeta('currency_bitcoin', Icons.currency_bitcoin_rounded, 'Crypto', 'crypto bitcoin btc eth coindcx'),
  IconMeta('diamond', Icons.diamond_rounded, 'Gold', 'gold jewellery sgb luxury'),
  IconMeta('repeat', Icons.repeat_rounded, 'Recurring', 'repeat auto sip schedule'),
  IconMeta('more_horiz', Icons.more_horiz_rounded, 'Other', 'misc other general'),
];

final Map<String, IconData> kIconRegistry = {
  for (final m in kIconMetaList) m.key: m.icon,
};

const List<int> kAccentColors = [
  0xFFFF5E73, // Coral
  0xFF8374FF, // Iris
  0xFF00D69A, // Mint
  0xFFF5C451, // Gold
  0xFF38BDF8, // Sky
  0xFFFF8A4C, // Tangerine
  0xFFE879F9, // Orchid
  0xFF2DD4BF, // Teal
  0xFFA3E635, // Lime
  0xFFFB7185, // Rose
  0xFF60A5FA, // Cobalt
  0xFFC084FC, // Lavender
];

IconData iconForName(String name) => kIconRegistry[name] ?? Icons.category_rounded;

class CategoryBadge extends StatelessWidget {
  const CategoryBadge({
    super.key,
    required this.iconName,
    required this.color,
    this.size = 42,
    this.radius = 14,
  });

  final String iconName;
  final Color color;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: color.withValues(alpha: 0.28), width: 1),
      ),
      child: Icon(
        iconForName(iconName),
        color: color,
        size: size * 0.48,
      ),
    );
  }
}

/// One-handed searchable icon picker bottom sheet for categories, subcategories & recurring schedules.
Future<String?> showIconPickerSheet(
  BuildContext context, {
  String? currentIcon,
  Color? accentColor,
  String title = 'CHOOSE ICON',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.p.surface,
    builder: (_) => _IconPickerSheet(
      currentIcon: currentIcon,
      accentColor: accentColor,
      title: title,
    ),
  );
}

class _IconPickerSheet extends StatefulWidget {
  const _IconPickerSheet({
    required this.currentIcon,
    required this.accentColor,
    required this.title,
  });

  final String? currentIcon;
  final Color? accentColor;
  final String title;

  @override
  State<_IconPickerSheet> createState() => _IconPickerSheetState();
}

class _IconPickerSheetState extends State<_IconPickerSheet> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final tint = widget.accentColor ?? p.accent;
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? kIconMetaList
        : kIconMetaList
            .where((m) =>
                m.label.toLowerCase().contains(q) ||
                m.key.toLowerCase().contains(q) ||
                m.keywords.toLowerCase().contains(q))
            .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).viewInsets.bottom + 12),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.62,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(widget.title, style: microLabel(p.textSecondary)),
                  const Spacer(),
                  Text('${filtered.length} icons', style: TextStyle(color: p.textTertiary, fontSize: 11)),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                autofocus: false,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Search food, gym, metro, sip, rent, gift...',
                  hintStyle: TextStyle(color: p.textTertiary, fontSize: 12.5),
                  prefixIcon: Icon(Icons.search_rounded, size: 19, color: p.textTertiary),
                  suffixIcon: q.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear_rounded, size: 17, color: p.textTertiary),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: p.surfaceElevated,
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: p.border)),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  itemCount: filtered.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.92,
                  ),
                  itemBuilder: (_, i) {
                    final m = filtered[i];
                    final active = m.key == widget.currentIcon;
                    return InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context, m.key);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                        decoration: BoxDecoration(
                          color: active ? tint.withValues(alpha: 0.2) : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: active ? tint : p.border),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(m.icon, size: 22, color: active ? tint : p.textPrimary),
                            const SizedBox(height: 4),
                            Text(
                              m.label,
                              style: TextStyle(
                                color: active ? tint : p.textTertiary,
                                fontSize: 9.2,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
