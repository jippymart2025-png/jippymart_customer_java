import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'package:jippymart_customer/app/favourite_screens/provider/favorite_provider.dart';
import 'package:jippymart_customer/app/home_screen/screen/home_screen/provider/home_provider.dart';
import 'package:jippymart_customer/constant/constant.dart';
import 'package:jippymart_customer/constant/show_toast_dialog.dart';
import 'package:jippymart_customer/models/AttributesModel.dart';
import 'package:jippymart_customer/models/cart_product_model.dart';
import 'package:jippymart_customer/models/coupon_model.dart';
import 'package:jippymart_customer/models/favourite_item_model.dart';
import 'package:jippymart_customer/models/outlet_details.dart';
import 'package:jippymart_customer/models/product_model.dart';
import 'package:jippymart_customer/models/vendor_category_model.dart';
import 'package:jippymart_customer/models/vendor_model.dart';
import 'package:jippymart_customer/services/cart_api_service.dart';
import 'package:jippymart_customer/services/cart_provider.dart';
import 'package:jippymart_customer/services/group_order_session.dart';
import 'package:jippymart_customer/services/promotional_cache_service.dart';
import 'package:jippymart_customer/utils/fire_store_utils.dart';
import 'package:jippymart_customer/utils/performance_monitor.dart';
import 'package:jippymart_customer/utils/restaurant_status_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:jippymart_customer/utils/utils/app_constant.dart';
import 'package:jippymart_customer/utils/utils/common.dart';
import 'package:jippymart_customer/utils/utils/sql_storage_const.dart';

import '../../group_order_section/service/group_order_api_service.dart';
import 'package:jippymart_customer/core/network/auth_http_client.dart';

/// STATIC HELPER METHODS - Moved outside the class
class RestaurantApiHelper {
  static final Map<String, Future<Map<String, dynamic>>> _pendingOutletDetails =
      {};

  static bool isValidOutletId(String? outletId) {
    if (outletId == null) return false;
    final id = outletId.trim();
    if (id.isEmpty || id == '0' || id == 'null') return false;
    final parsed = int.tryParse(id);
    return parsed != null && parsed > 0;
  }

  // static Future<List<CouponModel>> getRestaurantCoupons({
  //   required String restaurantId,
  //   required String zoneId,
  // }) async {
  //   try {
  //     String baseUrl = "${AppConst.baseUrl}coupons/restaurant";
  //
  //     Map<String, String> queryParams = {'zone_id': zoneId};
  //
  //     if (restaurantId.isNotEmpty) {
  //       queryParams['resturant_id'] = restaurantId;
  //     }
  //
  //     String url = Uri.parse(
  //       baseUrl,
  //     ).replace(queryParameters: queryParams).toString();
  //
  //     final response = await http.get(
  //       Uri.parse(url),
  //       headers: await getHeaders(),
  //     );
  //
  //     debugPrint("getRestaurantCoupons $url");
  //     debugPrint("getRestaurantCoupons ${response.body}");
  //
  //     if (response.statusCode == 200) {
  //       final Map<String, dynamic> responseData = json.decode(response.body);
  //
  //       if (responseData['success'] == true) {
  //         List<dynamic> data = responseData['data'];
  //         return data.map((json) => CouponModel.fromJson(json)).toList();
  //       } else {
  //         throw Exception('Failed to load coupons: ${responseData['message']}');
  //       }
  //     } else {
  //       throw Exception(
  //         'Failed to load coupons. Status code: ${response.statusCode}',
  //       );
  //     }
  //   } catch (e) {
  //     debugPrint('Error fetching coupons: $e');
  //     rethrow;
  //   }
  // }
  //
  // static Future<List<CouponModel>> getMartCoupons({
  //   required String restaurantId,
  // }) async {
  //   try {
  //     String url =
  //         "${AppConst.baseUrl}coupons/mart${restaurantId == "" ? "" : "?resturant_id=$restaurantId"}";
  //     debugPrint(" getMartCoupons ${url}");
  //     final response = await http.get(
  //       Uri.parse(url),
  //       headers: await getHeaders(),
  //     );
  //     if (response.statusCode == 200) {
  //       final Map<String, dynamic> responseData = json.decode(response.body);
  //       if (responseData['success'] == true) {
  //         List<dynamic> data = responseData['data'];
  //         return data.map((json) => CouponModel.fromJson(json)).toList();
  //       } else {
  //         throw Exception('Failed to load coupons: ${responseData['message']}');
  //       }
  //     } else {
  //       throw Exception(
  //         'Failed to load coupons. Status code: ${response.statusCode}',
  //       );
  //     }
  //   } catch (e) {
  //     debugPrint('Error fetching mart coupons: $e');
  //     rethrow;
  //   }
  // }

  /// Fetches active coupons from `GET /api/div/coupons/active`.
  ///
  /// The response is a bare JSON list (e.g. `[{couponId, couponCode, ...}]`)
  /// rather than the `{success, data}` envelope used by the legacy endpoints.
  /// For robustness the `{success, data}` wrapper is also tolerated.
  static Future<List<CouponModel>> getActiveCoupons() async {
    try {
      String url = "${AppConst.baseUrl}div/coupons/active";
      debugPrint("getActiveCoupons $url");
      final response = await authHttp.get(
        Uri.parse(url),
        headers: await getHeaders(),
      );
      debugPrint("getActiveCoupons ${response.body}");

      List<dynamic> data;
      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        if (decoded is List) {
          data = decoded;
        } else if (decoded is Map<String, dynamic> &&
            decoded['success'] == true &&
            decoded['data'] is List) {
          data = decoded['data'];
        } else {
          throw Exception('Failed to load active coupons: unexpected response');
        }
      } else {
        throw Exception(
          'Failed to load active coupons. Status code: ${response.statusCode}',
        );
      }

      return data.map((json) => CouponModel.fromJson(json)).toList();
    } catch (e) {
      debugPrint('Error fetching active coupons: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> getRestaurantProducts({
    required String restaurantId,
    String? search,
    bool? isVeg,
    bool? isNonVeg,
    bool? offerOnly,
  }) async {
    if (!isValidOutletId(restaurantId)) {
      debugPrint('Outlet details skipped: invalid outletId="$restaurantId"');
      throw ArgumentError('outletId must be a valid non-zero restaurant id');
    }

    final normalizedId = restaurantId.trim();
    final cacheKey = [
      normalizedId,
      search ?? '',
      isVeg == true ? '1' : '0',
      isNonVeg == true ? '1' : '0',
      offerOnly == true ? '1' : '0',
    ].join('|');

    final pending = _pendingOutletDetails[cacheKey];
    if (pending != null) {
      debugPrint('Outlet details deduped: $cacheKey');
      return pending;
    }

    final request = _fetchRestaurantProducts(
      restaurantId: normalizedId,
      search: search,
      isVeg: isVeg,
      isNonVeg: isNonVeg,
      offerOnly: offerOnly,
    );
    _pendingOutletDetails[cacheKey] = request;

    try {
      return await request;
    } finally {
      _pendingOutletDetails.remove(cacheKey);
    }
  }

  static Future<Map<String, dynamic>> _fetchRestaurantProducts({
    required String restaurantId,
    String? search,
    bool? isVeg,
    bool? isNonVeg,
    bool? offerOnly,
  }) async {
    try {
      final customerId = await SqlStorageConst.getUserId();
      final Map<String, String> queryParams = {
        'outletId': restaurantId,
        'userType': 'CUSTOMER',
        if (customerId != null && customerId.isNotEmpty && customerId != '0')
          'customerId': customerId,
      };

      if (search != null && search.isNotEmpty) {
        queryParams['search'] = search;
      }

      if (isVeg == true) {
        queryParams['is_veg'] = 'true';
      }

      if (isNonVeg == true) {
        queryParams['is_nonveg'] = 'true';
      }

      if (offerOnly == true) {
        queryParams['offer_only'] = 'true';
      }

      final uri = Uri.parse(
        '${AppConst.defaultBaseUrl}fm/outlets/getOutletDetails',
      ).replace(queryParameters: queryParams);

      final stopwatch = Stopwatch()..start();
      debugPrint('Outlet details API: $uri');

      final response = await authHttp
          .get(uri, headers: await getHeaders())
          .timeout(const Duration(seconds: 10));

      debugPrint(
        'Outlet details HTTP ${response.statusCode} in ${stopwatch.elapsedMilliseconds}ms',
      );

      if (response.statusCode == 200) {
        // Decode + unwrap JSON off the UI isolate; model hydration happens after.
        return compute(
          RestaurantApiHelper.parseOutletDetailsResponse,
          response.body,
        );
      }

      final responseDetails = response.body.trim();
      throw Exception(
        'HTTP ${response.statusCode}'
        '${responseDetails.isEmpty ? '' : ': $responseDetails'}',
      );
    } catch (e) {
      debugPrint('Outlet details API error: $e');
      rethrow;
    }
  }

  /// Top-level-friendly parser for [compute].
  /// Decodes JSON and normalizes nested product maps off the UI isolate.
  static Map<String, dynamic> parseOutletDetailsResponse(String body) {
    final decoded = json.decode(body);

    late final Map<String, dynamic> data;
    if (decoded is Map<String, dynamic>) {
      if (decoded['success'] == true &&
          decoded['data'] is Map<String, dynamic>) {
        data = Map<String, dynamic>.from(decoded['data'] as Map);
      } else if (decoded.containsKey('outletId') ||
          decoded.containsKey('categories')) {
        data = decoded;
      } else {
        throw Exception(decoded['message']?.toString() ?? 'Unknown API Error');
      }
    } else {
      throw Exception('Invalid outlet details response');
    }

    // Pre-inject category/vendor fields so main-isolate fromApiJson is cheaper
    final outletId = data['outletId']?.toString() ?? '';
    final categories = data['categories'];
    if (categories is List) {
      for (final raw in categories) {
        if (raw is! Map) continue;
        final cat = Map<String, dynamic>.from(raw);
        final categoryId = cat['categoryId']?.toString() ?? '';
        final categoryName = cat['categoryName']?.toString() ?? '';
        final products = cat['products'];
        if (products is List) {
          for (var i = 0; i < products.length; i++) {
            final item = products[i];
            if (item is! Map) continue;
            final product = Map<String, dynamic>.from(item);
            product['categoryId'] = categoryId;
            product['categoryName'] = categoryName;
            product['vendorID'] = outletId;
            products[i] = product;
          }
        }
      }
    }

    return data;
  }

  static List<dynamic> _parseNearbyOutletsList(
    Map<String, dynamic> jsonResponse,
  ) {
    final outlets = jsonResponse['outlets'];
    if (outlets is List && outlets.isNotEmpty) return outlets;

    final data = jsonResponse['data'];
    if (data is List && data.isNotEmpty) return data;
    if (data is Map<String, dynamic>) {
      final nested = data['outlets'];
      if (nested is List && nested.isNotEmpty) return nested;
    }

    if (jsonResponse['success'] == true && outlets is List) return outlets;
    return const [];
  }

  static String _nearbyCacheKey = '';
  static List<VendorModel> _nearbyCache = [];

  static void clearNearbyOutletsCache() {
    _nearbyCacheKey = '';
    _nearbyCache = [];
  }

  /// Single nearby-outlets fetch shared across home, zone check, and restaurant list.
  static Future<List<VendorModel>> fetchNearbyOutlets({
    required double latitude,
    required double longitude,
    bool forceRefresh = false,
  }) async {
    final cacheKey = '$latitude|$longitude';

    if (!forceRefresh &&
        _nearbyCacheKey == cacheKey &&
        _nearbyCache.isNotEmpty) {
      debugPrint('[OUTLET_API] Returning cached outlets');
      return List<VendorModel>.from(_nearbyCache);
    }

    final uri = Uri.parse(
      '${AppConst.defaultBaseUrl}fm/outlets/customer/nearby'
      '?lat=$latitude&lng=$longitude',
    );

    debugPrint('[OUTLET_API] URL: $uri');

    try {
      final response = await authHttp
          .get(uri, headers: await getHeaders())
          .timeout(const Duration(seconds: 15));

      debugPrint('[OUTLET_API] Status: ${response.statusCode}');
      debugPrint('[OUTLET_API] Response: ${response.body}');

      if (response.statusCode != 200) {
        debugPrint('[OUTLET_API] HTTP error: ${response.statusCode}');
        return [];
      }

      final decoded = json.decode(response.body);

      if (decoded is! Map<String, dynamic>) {
        debugPrint('[OUTLET_API] Invalid response format');
        return [];
      }

      final outletsList = _parseNearbyOutletsList(decoded);

      debugPrint('[OUTLET_API] Parsed outlet count: ${outletsList.length}');

      final restaurants = <VendorModel>[];

      for (final item in outletsList) {
        if (item is! Map) {
          debugPrint('[OUTLET_API] Skipping invalid item: ${item.runtimeType}');
          continue;
        }

        try {
          final outletJson = Map<String, dynamic>.from(item);

          debugPrint('[OUTLET_API] Parsing outlet: $outletJson');

          final vendor = VendorModel.fromJson(outletJson);

          debugPrint(
            '[OUTLET_API] Vendor created: '
            'id=${vendor.id}, '
            'title=${vendor.title}, '
            'distance=${vendor.distanceKm}',
          );

          restaurants.add(vendor);
        } catch (e, stackTrace) {
          debugPrint('[OUTLET_API] Vendor parsing failed: $e');
          debugPrint('$stackTrace');
        }
      }

      debugPrint('[OUTLET_API] FINAL OUTLET COUNT: ${restaurants.length}');

      _nearbyCacheKey = cacheKey;
      _nearbyCache = List<VendorModel>.from(restaurants);

      return restaurants;
    } catch (e, stackTrace) {
      debugPrint('[OUTLET_API] Exception: $e');
      debugPrint('$stackTrace');
      return [];
    }
  }

  /// Checks if food service is available at coordinates using outlet APIs.
  // static Future<bool> checkOutletServiceAvailable({
  //   required double latitude,
  //   required double longitude,
  //   String? outletId,
  // }) async {
  //   try {
  //     final restaurants = await fetchNearbyOutlets(
  //       latitude: latitude,
  //       longitude: longitude,
  //     );
  //     if (restaurants.isNotEmpty) return true;
  //
  //     if (RestaurantApiHelper.isValidOutletId(outletId)) {
  //       await getRestaurantProducts(restaurantId: outletId!);
  //       return true;
  //     }
  //
  //     return false;
  //   } catch (e) {
  //     debugPrint('[OUTLET_SERVICE] unavailable: $e');
  //     return false;
  //   }
  // }
}

/// SMART CACHE SYSTEM
class RestaurantCache {
  static final Map<String, RestaurantCacheData> _cache = {};
  static final Duration _cacheDuration = Duration(minutes: 10);

  static RestaurantCacheData? get(String restaurantId) {
    final data = _cache[restaurantId];
    if (data == null) return null;

    if (DateTime.now().difference(data.timestamp) > _cacheDuration) {
      _cache.remove(restaurantId);
      return null;
    }

    return data;
  }

  static void set(String restaurantId, RestaurantCacheData data) {
    _cache[restaurantId] = data.copyWith(timestamp: DateTime.now());
  }

  static void clear(String restaurantId) {
    _cache.remove(restaurantId);
  }

  static void clearAll() {
    _cache.clear();
  }
}

class RestaurantCacheData {
  final String restaurantId;
  final List<ProductModel> products;
  final List<VendorCategoryModel> categories;
  final VendorModel? vendor;
  final bool isFavourite;
  final DateTime timestamp;

  RestaurantCacheData({
    required this.restaurantId,
    required this.products,
    required this.categories,
    this.vendor,
    this.isFavourite = false,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  RestaurantCacheData copyWith({
    String? restaurantId,
    List<ProductModel>? products,
    List<VendorCategoryModel>? categories,
    List<CouponModel>? coupons,
    VendorModel? vendor,
    bool? isFavourite,
    DateTime? timestamp,
  }) {
    return RestaurantCacheData(
      restaurantId: restaurantId ?? this.restaurantId,
      products: products ?? this.products,
      categories: categories ?? this.categories,
      vendor: vendor ?? this.vendor,
      isFavourite: isFavourite ?? this.isFavourite,
      timestamp: timestamp ?? this.timestamp,
    );
  }
}

/// OPTIMIZED RESTAURANT DETAILS PROVIDER
class RestaurantDetailsProvider extends ChangeNotifier {
  // Pre-initialize controllers to avoid null checks
  final TextEditingController searchEditingController = TextEditingController();
  final ScrollController scrollControllerProduct = ScrollController();
  final ScrollController scrollController = ScrollController();
  final PageController pageController = PageController();
  final CartProvider cartProvider = CartProvider();

  // State variables with initial values
  bool isLoading = false;
  String? loadError;
  bool productsLoading = false;
  bool isSearching = false;
  bool isVag = false;
  bool isNonVag = false;
  bool isOfferFilter = false;
  int currentPage = 0;
  int selectedCategoryIndex = 0;
  int quantity = 1;
  int _cartSyncVersion = 0;

  // Data collections with initial empty lists
  VendorModel vendorModel = VendorModel();
  List<ProductModel> allProductList = [];
  List<ProductModel> productList = [];
  List<VendorCategoryModel> vendorCategoryList = [];
  List<CouponModel> couponList = [];
  List<AttributesModel> attributesList = [];
  List<FavouriteItemModel> favouriteItemList = [];
  List<String> favoriteProductIds = [];
  int _favoritesVersion = 0;

  // Selection lists
  List<dynamic> selectedVariants = [];
  List<dynamic> selectedIndexVariants = [];
  List<dynamic> selectedIndexArray = [];
  List<dynamic> selectedAddOns = [];

  // Internal state
  bool _hasInitialData = false;
  bool _isRestaurantFavorite = false;
  bool _promotionsLoaded = false;
  bool _isPromotionalLoading = false;
  String _lastSearchQuery = '';
  String? _scrollToProductId;
  bool _shouldScrollToProduct = false;
  int? _groupOrderInvitationId;
  int? _groupOrderHostCustomerId;
  String? _loadingRestaurantId;
  Future<void>? _activeLoadFuture;

  // Cache maps
  final Map<String, GlobalKey> categoryKeys =
      {}; // Made public for external access
  final Map<String, List<ProductModel>> _categoryProductsMap = {};
  final Set<String> _allProductsWithPromotions = {};
  final Map<String, Map<String, dynamic>> _promotionDataCache = {};
  final Map<String, int> _promotionLimitCache = {};
  final Map<String, bool> _promotionCheckedCache = {};
  final Map<String, int> _serverCartQuantities = {};

  /// Categories start expanded so products are visible immediately.
  final Set<int> _expandedCategoryIndices = {};
  bool _expandAllCategoriesByDefault = true;

  // Controllers
  StreamSubscription<List<CartProductModel>>? _cartSubscription;
  Timer? _sliderTimer;
  Timer? _searchDebounceTimer;

  RestaurantDetailsProvider({String? scrollToProductId})
    : _scrollToProductId = scrollToProductId {
    _shouldScrollToProduct = scrollToProductId != null;
  }

  // Getters
  bool get promotionsLoaded => _promotionsLoaded;

  bool get isRestaurantFavorite => _isRestaurantFavorite;

  int? get activeGroupOrderInvitationId => _groupOrderInvitationId;

  int? get activeGroupOrderHostCustomerId => _groupOrderHostCustomerId;

  /// Signature for menu list rebuilds (avoids full-screen Consumer).
  int get menuContentSignature => Object.hash(
    productList.length,
    vendorCategoryList.length,
    allProductList.length,
    isVag,
    isNonVag,
    isOfferFilter,
    searchEditingController.text,
    _favoritesVersion,
    Object.hashAll(_expandedCategoryIndices),
    Object.hashAll(
      _serverCartQuantities.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    vendorModel.id,
    vendorModel.title,
  );

  void setGroupOrderContext({
    required int groupOrderInvitationId,
    required int hostCustomerId,
    String? groupCode,
    VendorModel? restaurant,
    int? deliveryAddressId,
  }) {
    _groupOrderInvitationId = groupOrderInvitationId;
    _groupOrderHostCustomerId = hostCustomerId;
    if (restaurant != null) {
      GroupOrderSession.instance.start(
        groupOrdersInvitationId: groupOrderInvitationId,
        hostCustomerId: hostCustomerId,
        groupCode: groupCode ?? GroupOrderSession.instance.groupCode ?? '',
        restaurant: restaurant,
        deliveryAddressId: deliveryAddressId,
      );
    }
    notifyListeners();
  }

  void clearGroupOrderContext() {
    _groupOrderInvitationId = null;
    _groupOrderHostCustomerId = null;
    notifyListeners();
  }

  /// Getter for public access to categoryKeys
  Map<String, GlobalKey> getCategoryKeys() => Map.from(categoryKeys);

  /// INITIALIZATION - OPTIMIZED WITH CACHE
  /// Keep both methods for compatibility
  Future<void> initFunction({
    required VendorModel vendorModels,
    bool forceRefresh = false,
  }) async {
    await getArgument(vendorModels: vendorModels, forceRefresh: forceRefresh);
  }

  Future<void> getArgument({
    required VendorModel vendorModels,
    bool forceRefresh = false,
  }) async {
    // Normal restaurant browsing should use the regular cart, not group cart.
    clearGroupOrderContext();

    final restaurantId = vendorModels.id?.trim();
    if (!RestaurantApiHelper.isValidOutletId(restaurantId)) {
      debugPrint(
        '🔥 getArgument blocked: invalid restaurant id="$restaurantId"',
      );
      ShowToastDialog.showToast("Restaurant unavailable");
      isLoading = false;
      notifyListeners();
      return;
    }

    // Avoid repeated getOutletDetails calls for the same restaurant.
    if (!forceRefresh &&
        _loadingRestaurantId == restaurantId &&
        _activeLoadFuture != null) {
      debugPrint('🔥 getArgument deduped for restaurantId=$restaurantId');
      return _activeLoadFuture!;
    }

    if (!forceRefresh &&
        _hasInitialData &&
        vendorModel.id == restaurantId &&
        allProductList.isNotEmpty &&
        !isLoading) {
      debugPrint(
        '🔥 getArgument skipped: already loaded restaurantId=$restaurantId',
      );
      return;
    }

    // Clear previous state and immediately mark as loading so UI shows shimmer
    _clearState();
    isLoading = true;
    loadError = null;
    _loadingRestaurantId = restaurantId;
    notifyListeners();

    vendorModel = vendorModels;
    // Keep a stable non-zero id even if later API payloads omit outletId.
    vendorModel.id = restaurantId;

    debugPrint(
      '🔥 getArgument ASSIGNED => '
      'id=${vendorModel.id}, '
      'title=${vendorModel.title}',
    );

    final loadFuture = () async {
      try {
        if (forceRefresh) {
          RestaurantCache.clear(restaurantId!);
        }
        final cachedData = forceRefresh
            ? null
            : RestaurantCache.get(restaurantId!);
        if (cachedData != null) {
          await _loadFromCache(cachedData);
          return;
        }
        debugPrint(
          '🔥 BEFORE LOAD FRESH => '
          'id=${vendorModel.id}, '
          'title=${vendorModel.title}',
        );
        await _loadFreshData();
      } catch (e) {
        // initFunction is commonly started by the screen without awaiting it.
        // Keep request failures in provider state instead of leaking an
        // unhandled asynchronous exception into Flutter's zone.
        loadError = e.toString();
        debugPrint('Restaurant details load failed: $e');
        isLoading = false;
        notifyListeners();
      } finally {
        if (_loadingRestaurantId == restaurantId) {
          _loadingRestaurantId = null;
          _activeLoadFuture = null;
        }
      }
    }();

    _activeLoadFuture = loadFuture;
    await loadFuture;
  }

  void _clearState() {
    searchEditingController.clear();
    isVag = false;
    isNonVag = false;
    isOfferFilter = false;
    _lastSearchQuery = '';
    _hasInitialData = false;
    _allProductsWithPromotions.clear();
    _promotionDataCache.clear();
    _promotionCheckedCache.clear();
    _promotionsLoaded = false;
    _categoryProductsMap.clear();
    categoryKeys.clear();
    allProductList = [];
    productList = [];
    vendorCategoryList = [];
    couponList = [];
    favoriteProductIds = [];
    selectedVariants.clear();
    selectedIndexVariants.clear();
    selectedIndexArray.clear();
    selectedAddOns.clear();
    quantity = 1;
    _isRestaurantFavorite = false;
    _expandAllCategoriesByDefault = true;
    _expandedCategoryIndices.clear();
    _serverCartQuantities.clear();
  }

  Future<void> _loadFromCache(RestaurantCacheData cachedData) async {
    isLoading = true;
    notifyListeners();

    try {
      // Load cached data immediately so first paint is not blocked
      _restoreVendorAddressFromCache(cachedData.vendor);
      vendorCategoryList = cachedData.categories;
      allProductList = cachedData.products;
      productList = List.from(allProductList);
      _isRestaurantFavorite = cachedData.isFavourite;
      _restoreFavoriteProductsFromList(allProductList);
      _expandAllCategories();

      _buildCategoryProductMapping();
      _initializeCartStreamListener();
      animateSlider();

      _hasInitialData = true;
      isLoading = false;
      notifyListeners();

      // // Non-critical work in background
      // loadFavorites().then((_) {
      //   if (hasListeners) notifyListeners();
      // });
      // _loadAttributes();
      // Do not re-call getOutletDetails immediately after serving cache.
      // Pull-to-refresh uses forceRefresh when a fresh fetch is needed.
    } catch (e) {
      // If cache fails, load fresh data
      debugPrint(
        '🔥 BEFORE LOAD FRESH => '
        'id=${vendorModel.id}, '
        'title=${vendorModel.title}',
      );
      await _loadFreshData();
    }
  }

  Future<void> _loadFreshData() async {
    isLoading = true;
    notifyListeners();

    final restaurantId = vendorModel.id?.trim();
    if (!RestaurantApiHelper.isValidOutletId(restaurantId)) {
      isLoading = false;
      notifyListeners();
      throw ArgumentError('Invalid restaurant id: $restaurantId');
    }

    try {
      debugPrint('🔥 LOAD FRESH DATA => vendorModel.id=$restaurantId');
      await _loadCriticalDataInParallel(restaurantId: restaurantId!);

      _hasInitialData = true;
      isLoading = false;
      notifyListeners();
    } catch (e) {
      isLoading = false;
      ShowToastDialog.showToast("Failed to load restaurant data");
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _refreshDataInBackground() async {
    final restaurantId = vendorModel.id?.trim();
    if (!RestaurantApiHelper.isValidOutletId(restaurantId)) {
      debugPrint(
        'Background refresh skipped: invalid restaurant id="$restaurantId"',
      );
      return;
    }

    try {
      final previousFavorite = _isRestaurantFavorite;
      final freshData = await _fetchAllRestaurantData(restaurantId!);

      // Update cache with fresh data
      RestaurantCache.set(
        restaurantId,
        RestaurantCacheData(
          restaurantId: restaurantId,
          products: freshData.products,
          categories: freshData.categories,
          vendor: freshData.vendor ?? vendorModel,
          isFavourite: freshData.isFavourite,
        ),
      );

      if (_hasSignificantChanges(freshData) ||
          previousFavorite != freshData.isFavourite) {
        allProductList = freshData.products;
        productList = List.from(allProductList);
        vendorCategoryList = freshData.categories;

        _buildCategoryProductMapping();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Background refresh failed: $e');
    }
  }

  bool _hasSignificantChanges(RestaurantCacheData freshData) {
    return allProductList.length != freshData.products.length ||
        vendorCategoryList.length != freshData.categories.length;
  }

  /// Loads outlet details on the critical path; favorites/attributes are background.
  Future<void> _loadCriticalDataInParallel({
    required String restaurantId,
  }) async {
    final stopwatch = Stopwatch()..start();

    try {
      debugPrint('🔥 CRITICAL DATA restaurantId = $restaurantId');
      final restaurantData = await _fetchAllRestaurantData(restaurantId);

      RestaurantCache.set(restaurantId, restaurantData);

      vendorCategoryList = restaurantData.categories;
      allProductList = restaurantData.products;
      productList = List.from(allProductList);
      _expandAllCategories();

      _initializeCartStreamListener();
      animateSlider();
      _buildCategoryProductMapping();

      // Non-blocking: must not delay isLoading = false
      // loadFavorites().then((_) {
      //   if (hasListeners) notifyListeners();
      // });
      // _loadAttributes();

      debugPrint('Data loaded in ${stopwatch.elapsedMilliseconds}ms');
    } catch (e) {
      debugPrint('Critical loading failed: $e');
      rethrow;
    }
  }

  Future<RestaurantCacheData> _fetchAllRestaurantData(
    String restaurantId,
  ) async {
    if (!RestaurantApiHelper.isValidOutletId(restaurantId)) {
      throw ArgumentError('Invalid restaurant id: $restaurantId');
    }

    debugPrint('🔥 FETCH ALL RESTAURANT restaurantId = $restaurantId');
    try {
      final apiData = await RestaurantApiHelper.getRestaurantProducts(
        restaurantId: restaurantId,
      );

      final outletDetails = _applyOutletDetails(apiData);

      // final coupons = await _fetchCoupons(restaurantId);

      return RestaurantCacheData(
        restaurantId: restaurantId,
        products: outletDetails.allProducts,
        categories: outletDetails.vendorCategories,
        vendor: vendorModel,
        isFavourite: outletDetails.isFavourite,
      );
    } catch (e) {
      debugPrint('❌ Error fetching restaurant data: $e');
      rethrow;
    }
  }

  OutletDetails _applyOutletDetails(Map<String, dynamic> apiData) {
    final preservedId = vendorModel.id;
    final outletDetails = OutletDetails.fromJson(apiData);

    // Update restaurant details without clobbering a valid id with 0.
    vendorModel = outletDetails.toVendorModel(existing: vendorModel);
    if (!RestaurantApiHelper.isValidOutletId(vendorModel.id) &&
        RestaurantApiHelper.isValidOutletId(preservedId)) {
      vendorModel.id = preservedId;
    }
    _isRestaurantFavorite = outletDetails.isFavourite ?? false;

    // Initialize product favourites and active discounts from API response
    _allProductsWithPromotions.clear();

    for (final product in outletDetails.allProducts) {
      // Ensure vendorID is always set so that promotions and cart work correctly
      if (product.vendorID == null || product.vendorID!.isEmpty) {
        product.vendorID = vendorModel.id;
      }

      if (product.id != null && product.hasActiveDiscount) {
        _allProductsWithPromotions.add(product.id!);
      }
    }

    _restoreFavoriteProductsFromList(outletDetails.allProducts);

    debugPrint("Favourite Products: $favoriteProductIds");
    debugPrint("Promotional Products from API: $_allProductsWithPromotions");

    return outletDetails;
  }

  /// Syncs [favoriteProductIds] with the `isProductFavourite` flag from the
  /// outlet-details response. Products missing from a filtered/search response
  /// keep their previous state instead of being dropped.
  void _restoreFavoriteProductsFromList(List<ProductModel> products) {
    for (final product in products) {
      final id = product.id;
      if (id == null || id.isEmpty) continue;

      if (product.isProductFavourite == true) {
        if (!favoriteProductIds.contains(id)) {
          favoriteProductIds.add(id);
        }
      } else if (product.isProductFavourite == false) {
        favoriteProductIds.remove(id);
      }
    }
    _favoritesVersion++;
  }

  /// The outlet-details cache holds a full [VendorModel]. Keep the address
  /// fields from it so they are still available on cache hits.
  void _restoreVendorAddressFromCache(VendorModel? cachedVendor) {
    if (cachedVendor == null) return;

    vendorModel
      ..outletEmail = cachedVendor.outletEmail ?? vendorModel.outletEmail
      ..alternateOutletPhone =
          cachedVendor.alternateOutletPhone ?? vendorModel.alternateOutletPhone
      ..buildingNumber =
          cachedVendor.buildingNumber ?? vendorModel.buildingNumber
      ..road = cachedVendor.road ?? vendorModel.road
      ..landmark = cachedVendor.landmark ?? vendorModel.landmark
      ..areaId = cachedVendor.areaId ?? vendorModel.areaId
      ..areaName = cachedVendor.areaName ?? vendorModel.areaName
      ..cityId = cachedVendor.cityId ?? vendorModel.cityId
      ..cityName = cachedVendor.cityName ?? vendorModel.cityName
      ..stateId = cachedVendor.stateId ?? vendorModel.stateId
      ..stateName = cachedVendor.stateName ?? vendorModel.stateName;

    if ((vendorModel.outletName ?? '').isEmpty) {
      vendorModel.outletName = cachedVendor.outletName;
    }
    if ((vendorModel.title ?? '').isEmpty) {
      vendorModel.title = cachedVendor.title;
    }
  }

  /// OPTIMIZED DATA PARSING
  // Future<List<CouponModel>> _fetchCoupons(String restaurantId) async {
  //   try {
  //     final coupons = await RestaurantApiHelper.getRestaurantCoupons(
  //       restaurantId: restaurantId,
  //       zoneId: Constant.selectedZone!.id.toString(),
  //     );
  //
  //     return coupons
  //         .where((coupon) => coupon.isEnabled == true && _isCouponValid(coupon))
  //         .toList();
  //   } catch (e) {
  //     debugPrint('❌ Error loading coupons: $e');
  //     return [];
  //   }
  // }

  bool _isCouponValid(CouponModel coupon) {
    if (coupon.expiresAt == null) return true;
    try {
      return DateTime.parse(coupon.expiresAt!).isAfter(DateTime.now());
    } catch (e) {
      return true;
    }
  }

  /// PROMOTION LOADING - OPTIMIZED WITH BATCHING
  // Future<void> _loadAllPromotionsForRestaurant() async {
  //   if (_isPromotionalLoading || _promotionsLoaded) return;
  //
  //   _isPromotionalLoading = true;
  //
  //   final restaurantId = vendorModel.id ?? '';
  //   if (restaurantId.isEmpty || allProductList.isEmpty) {
  //     _isPromotionalLoading = false;
  //     _promotionsLoaded = true;
  //     return;
  //   }
  //
  //   try {
  //     // Get all product IDs
  //     final productIds = allProductList
  //         .where((p) => p.id != null && p.id!.isNotEmpty)
  //         .map((p) => p.id!)
  //         .toList();
  //
  //     if (productIds.isEmpty) {
  //       _promotionsLoaded = true;
  //       _isPromotionalLoading = false;
  //       return;
  //     }
  //
  //     // Use optimized bulk loading
  //     await PromotionalCacheService.loadAllRestaurantPromotions(
  //       restaurantId: restaurantId,
  //       productIds: productIds,
  //     );
  //
  //     // Get promotional products
  //     final promotionalProducts =
  //         PromotionalCacheService.getPromotionalProductsForRestaurant(
  //           restaurantId,
  //         );
  //
  //     // Update cache
  //     _allProductsWithPromotions.clear();
  //     _allProductsWithPromotions.addAll(promotionalProducts);
  //
  //     // Pre-cache promotion data
  //     for (final productId in promotionalProducts) {
  //       final data = PromotionalCacheService.getCachedPromotionalData(
  //         productId,
  //         restaurantId,
  //       );
  //       if (data != null) {
  //         final cacheKey = '$productId-$restaurantId';
  //         _promotionDataCache[cacheKey] = data;
  //         final limit = PromotionalCacheService.getPromotionalLimit(
  //           productId,
  //           restaurantId,
  //         );
  //         _promotionLimitCache[cacheKey] = limit;
  //       }
  //     }
  //
  //     _promotionsLoaded = true;
  //
  //     // Sort promotional items to top
  //     _sortProductsWithPromotionsFirst();
  //
  //     // Update UI
  //     notifyListeners();
  //   } catch (e) {
  //     debugPrint('❌ Error loading promotions: $e');
  //     _promotionsLoaded = true; // Mark as loaded even if failed
  //   } finally {
  //     _isPromotionalLoading = false;
  //   }
  // }

  void _sortProductsWithPromotionsFirst() {
    if (allProductList.isEmpty) return;

    // Use single pass partitioning
    final promotionalProducts = <ProductModel>[];
    final regularProducts = <ProductModel>[];

    for (final product in allProductList) {
      if (_allProductsWithPromotions.contains(product.id ?? '')) {
        promotionalProducts.add(product);
      } else {
        regularProducts.add(product);
      }
    }

    // Update lists
    allProductList = [...promotionalProducts, ...regularProducts];
    productList = List.from(allProductList);
  }

  /// CATEGORY-PRODUCT MAPPING - OPTIMIZED
  void _buildCategoryProductMapping() {
    _categoryProductsMap.clear();
    // Do NOT clear categoryKeys - replacing GlobalKeys causes duplicate key
    // errors and detached ExpansionTile paint (referenceBox.attached). Only
    // add keys for new indices and remove keys for indices no longer in list.
    final maxIndex = vendorCategoryList.length - 1;
    categoryKeys.removeWhere((key, _) {
      final match = RegExp(r'category_(\d+)').firstMatch(key);
      if (match == null) return false;
      final i = int.tryParse(match.group(1)!);
      return i != null && i > maxIndex;
    });

    // Build map in single pass
    for (var product in productList) {
      if (product.categoryID == null || product.categoryID!.isEmpty) continue;

      final categoryId = product.categoryID!;
      _categoryProductsMap.putIfAbsent(categoryId, () => []).add(product);
    }

    // Sort products within each category (promotional items first)
    for (final categoryId in _categoryProductsMap.keys) {
      final products = _categoryProductsMap[categoryId]!;
      products.sort((a, b) {
        final aHasPromo = _allProductsWithPromotions.contains(a.id ?? '');
        final bHasPromo = _allProductsWithPromotions.contains(b.id ?? '');
        if (aHasPromo && !bHasPromo) return -1;
        if (!aHasPromo && bHasPromo) return 1;
        return 0;
      });
    }

    // Create keys only for indices that don't have one (stable keys avoid
    // reparenting and InkFeature/referenceBox.attached crashes)
    for (int i = 0; i < vendorCategoryList.length; i++) {
      final categoryKey = _getCategoryKey(i);
      if (!categoryKeys.containsKey(categoryKey)) {
        categoryKeys[categoryKey] = GlobalKey();
      }
    }
  }

  String _getCategoryKey(int index) => 'category_$index';

  String? returnKeyCategories({required int index}) {
    String categoryKey = _getCategoryKey(index);
    if (!categoryKeys.containsKey(categoryKey)) {
      categoryKeys[categoryKey] = GlobalKey();
    }
    return categoryKey;
  }

  List<ProductModel> getProductsByCategory(String categoryId) {
    return _categoryProductsMap[categoryId] ?? [];
  }

  bool isCategoryExpanded(int index) {
    // Categories stay open so products are always visible.
    if (_expandAllCategoriesByDefault) return true;
    return _expandedCategoryIndices.contains(index);
  }

  void _expandAllCategories() {
    _expandAllCategoriesByDefault = true;
    _expandedCategoryIndices
      ..clear()
      ..addAll(List.generate(vendorCategoryList.length, (i) => i));
  }

  void toggleCategoryExpanded(int index) {
    // Keep menus open — do not collapse categories on tap.
    _expandAllCategoriesByDefault = true;
    _expandedCategoryIndices.add(index);
    notifyListeners();
  }

  void expandCategory(int index) {
    _expandAllCategoriesByDefault = true;
    if (_expandedCategoryIndices.add(index)) {
      notifyListeners();
    }
  }

  /// SEARCH - OPTIMIZED WITH DEBOUNCE AND CACHE
  void searchProduct(String query) {
    _searchDebounceTimer?.cancel();

    if (query.isEmpty) {
      _lastSearchQuery = '';
      isSearching = false;
      _applyLocalFilters();
      return;
    }

    _searchDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      _performSearch(query);
    });
  }

  void _performSearch(String query) {
    if (query.isEmpty) return;

    _lastSearchQuery = query;
    isSearching = true;
    notifyListeners();

    // Try local search first
    final localResults = _performLocalSearch(query);
    if (localResults.isNotEmpty) {
      productList = localResults;
      _buildCategoryProductMapping();
      isSearching = false;
      notifyListeners();

      // Do API search in background
      _performAPISearchInBackground(query);
    } else {
      // Fall back to API
      _performAPISearch(query);
    }
  }

  List<ProductModel> _performLocalSearch(String query) {
    if (allProductList.isEmpty) return [];

    final terms = query.toLowerCase().split(' ');
    return allProductList.where((product) {
      final name = product.name?.toLowerCase() ?? '';
      final description = product.description?.toLowerCase() ?? '';
      final category = product.categoryTitle?.toLowerCase() ?? '';

      return terms.every(
        (term) =>
            name.contains(term) ||
            description.contains(term) ||
            category.contains(term),
      );
    }).toList();
  }

  Future<void> _performAPISearch(String query) async {
    final restaurantId = vendorModel.id?.trim();
    if (!RestaurantApiHelper.isValidOutletId(restaurantId)) {
      isSearching = false;
      notifyListeners();
      return;
    }

    try {
      debugPrint('🔥 API SEARCH vendorModel.id = $restaurantId');

      final apiData = await RestaurantApiHelper.getRestaurantProducts(
        restaurantId: restaurantId!,
        search: query,
        isVeg: isVag,
        isNonVeg: isNonVag,
        offerOnly: isOfferFilter,
      );

      debugPrint('🔥 API SEARCH COMPLETED vendorModel.id = ${vendorModel.id}');

      final outletDetails = _applyOutletDetails(apiData);

      productList = outletDetails.allProducts;
      vendorCategoryList = outletDetails.vendorCategories;

      _buildCategoryProductMapping();
    } catch (e) {
      debugPrint('❌ API search failed: $e');
    } finally {
      isSearching = false;
      notifyListeners();
    }
  }

  Future<void> _performAPISearchInBackground(String query) async {
    final restaurantId = vendorModel.id?.trim();
    if (!RestaurantApiHelper.isValidOutletId(restaurantId)) return;

    try {
      final apiData = await RestaurantApiHelper.getRestaurantProducts(
        restaurantId: restaurantId!,
        search: query,
        isVeg: isVag,
        isNonVeg: isNonVag,
        offerOnly: isOfferFilter,
      );

      debugPrint(
        '🔥 getRestaurantProducts RECEIVED restaurantId = $restaurantId',
      );
      final outletDetails = _applyOutletDetails(apiData);
      final apiProducts = outletDetails.allProducts;
      if (_lastSearchQuery == query && apiProducts.isNotEmpty) {
        productList = apiProducts;
        vendorCategoryList = outletDetails.vendorCategories;
        _buildCategoryProductMapping();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('❌ Background API search failed: $e');
    }
  }

  /// FILTERING - OPTIMIZED
  void _applyLocalFilters() {
    if (allProductList.isEmpty) {
      productList = [];
      _buildCategoryProductMapping();
      return;
    }

    List<ProductModel> filteredList = List.from(allProductList);

    // Apply filters
    if (isVag && !isNonVag) {
      filteredList = filteredList.where((p) => p.veg == true).toList();
    } else if (isNonVag && !isVag) {
      filteredList = filteredList.where((p) => p.nonveg == true).toList();
    }

    if (isOfferFilter) {
      filteredList = filteredList.where((product) {
        final disPrice = double.tryParse(product.disPrice ?? '0') ?? 0;
        final price = double.tryParse(product.price ?? '0') ?? 0;
        return disPrice > 0 && disPrice < price;
      }).toList();
    }

    if (_lastSearchQuery.isNotEmpty) {
      filteredList = _performLocalSearch(
        _lastSearchQuery,
      ).where((product) => filteredList.contains(product)).toList();
    }

    productList = filteredList;
    _buildCategoryProductMapping();
  }

  void filterRecord() async {
    if (_hasInitialData && _lastSearchQuery.isEmpty) {
      _applyLocalFilters();
      notifyListeners();
    } else {
      await loadProductsViaAPI();
    }
  }

  void toggleOfferFilter() {
    isOfferFilter = !isOfferFilter;

    if (isOfferFilter) {
      isVag = false;
      isNonVag = false;
    }

    filterRecord();
  }

  void clearAllFilters() {
    isVag = false;
    isNonVag = false;
    isOfferFilter = false;
    _lastSearchQuery = '';
    searchEditingController.clear();
    isSearching = false;

    if (_hasInitialData) {
      productList = List.from(allProductList);
      _buildCategoryProductMapping();
      notifyListeners();
    } else {
      loadProductsViaAPI();
    }
  }

  /// FAVORITES MANAGEMENT
  // Future<void> loadFavorites() async {
  //   try {
  //     if (Constant.userModel == null) return;
  //
  //     final favoriteItems = await FavouriteProvider.getFavouriteFoods();
  //     favoriteProductIds = favoriteItems
  //         .where((item) => item.id != null)
  //         .map((item) => item.id.toString())
  //         .toList();
  //   } catch (e) {
  //     debugPrint('❌ Error loading favorites: $e');
  //   }
  // }

  Future<void> toggleRestaurantFavorite() async {
    try {
      if (Constant.userModel == null) {
        ShowToastDialog.showToast("Please login to add favorites");
        return;
      }

      final customerId =
          int.tryParse(await SqlStorageConst.getUserId() ?? '') ?? 0;
      final outletId = int.tryParse(vendorModel.id ?? '') ?? 0;

      if (customerId == 0 || outletId == 0) {
        ShowToastDialog.showToast("Failed to update favorites");
        return;
      }

      final previousState = _isRestaurantFavorite;
      _isRestaurantFavorite = !previousState;
      notifyListeners();

      final success = await FavouriteProvider.toggleFavoriteOutlet(
        customerId: customerId,
        outletId: outletId,
      );

      if (!success) {
        _isRestaurantFavorite = previousState;
        notifyListeners();
        ShowToastDialog.showToast("Failed to update favorites");
        return;
      }

      ShowToastDialog.showToast(
        _isRestaurantFavorite
            ? "Added to favourites"
            : "Removed from favorites",
      );
    } catch (e) {
      debugPrint('❌ Error toggling restaurant favorite: $e');
      ShowToastDialog.showToast("Failed to update favorites");
    }
  }

  Future<void> toggleProductFavorite(String productId) async {
    try {
      if (Constant.userModel == null) {
        ShowToastDialog.showToast("Please login to add favorites");
        return;
      }

      final id = productId.trim();
      if (id.isEmpty) return;

      final wasFavorite = favoriteProductIds.contains(id);

      // Update the icon immediately; roll back if the API call fails.
      _setProductFavoriteState(id, !wasFavorite);
      notifyListeners();

      final success = await FavouriteProvider.addFavouriteFood(id);

      if (!success) {
        _setProductFavoriteState(id, wasFavorite);
        notifyListeners();
        ShowToastDialog.showToast("Failed to update favorites");
        return;
      }

      ShowToastDialog.showToast(
        wasFavorite ? "Removed from favorites" : "Added to favourites",
      );
    } catch (e) {
      debugPrint("❌ Error toggling product favorite: $e");
      ShowToastDialog.showToast("Failed to update favorites");
    }
  }

  void _setProductFavoriteState(String productId, bool isFavorite) {
    if (isFavorite) {
      if (!favoriteProductIds.contains(productId)) {
        favoriteProductIds.add(productId);
      }
    } else {
      favoriteProductIds.remove(productId);
    }

    for (final product in allProductList) {
      if (product.id == productId) {
        product.isProductFavourite = isFavorite;
      }
    }

    _favoritesVersion++;
  }

  bool isProductFavorite(String productId) {
    return favoriteProductIds.contains(productId);
  }

  /// PROMOTION METHODS - OPTIMIZED
  bool hasActivePromotion(String productId, String restaurantId) {
    if (productId.isEmpty) return false;

    // Check direct product object in memory
    final directProduct = allProductList.firstWhereOrNull(
      (p) => p.id?.toString() == productId,
    );
    if (directProduct != null && directProduct.hasActiveDiscount) {
      return true;
    }

    if (restaurantId.isEmpty) return false;

    // Check memory cache first
    if (_allProductsWithPromotions.contains(productId)) return true;
    if (_promotionCheckedCache[productId] == true) return true;

    // Check service
    final hasPromo = PromotionalCacheService.isPromotionalAvailable(
      productId,
      restaurantId,
    );

    // Cache result
    _promotionCheckedCache[productId] = hasPromo;
    if (hasPromo) _allProductsWithPromotions.add(productId);

    return hasPromo;
  }

  Map<String, dynamic>? getActivePromotionForProduct({
    required String productId,
    required String restaurantId,
  }) {
    if (productId.isEmpty) return null;

    // Check if the ProductModel itself has activeDiscountsDto
    final directProduct = allProductList.firstWhereOrNull(
      (p) => p.id?.toString() == productId,
    );
    if (directProduct != null && directProduct.hasActiveDiscount) {
      if (directProduct.activeDiscountsDto is Map) {
        final map = Map<String, dynamic>.from(
          directProduct.activeDiscountsDto as Map,
        );
        final rawPrice =
            double.tryParse(directProduct.price?.toString() ?? '0') ?? 0;
        final discountAmount =
            double.tryParse(map['discountAmount']?.toString() ?? '0') ?? 0;
        final priceType = map['priceType']?.toString();

        double specialPrice = rawPrice;
        // DO NOT REDUCE PRICE FOR PROMOTIONS PER USER REQUEST
        // if (priceType == 'PERCENTAGE') {
        //   specialPrice = (rawPrice - (rawPrice * (discountAmount / 100))).clamp(0, double.infinity);
        // } else {
        //   specialPrice = (rawPrice - discountAmount).clamp(0, double.infinity);
        // }

        map['special_price'] = specialPrice;
        map['discount'] = discountAmount;
        map['offer_name'] = map['offerName'];
        map['plan_type'] = map['planType'];
        return map;
      }
    }

    if (restaurantId.isEmpty) return null;

    final cacheKey = '$productId-$restaurantId';

    // Check memory cache
    if (_promotionDataCache.containsKey(cacheKey)) {
      return _promotionDataCache[cacheKey];
    }

    // Check service
    final data = PromotionalCacheService.getCachedPromotionalData(
      productId,
      restaurantId,
    );

    if (data != null) {
      _promotionDataCache[cacheKey] = data;
      return data;
    }

    return null;
  }

  int? getPromotionalItemLimit(String productId, String restaurantId) {
    final cacheKey = '$productId-$restaurantId';

    if (_promotionLimitCache.containsKey(cacheKey)) {
      final limit = _promotionLimitCache[cacheKey]!;
      return limit > 0 ? limit : null;
    }

    final limit = PromotionalCacheService.getPromotionalLimit(
      productId,
      restaurantId,
    );

    _promotionLimitCache[cacheKey] = limit;
    return limit > 0 ? limit : null;
  }

  bool isPromotionalItemQuantityAllowed(
    String productId,
    String restaurantId,
    int currentQuantity,
  ) {
    if (currentQuantity <= 0) return true;

    final limit = getPromotionalItemLimit(productId, restaurantId);
    if (limit == null) return true;

    return currentQuantity <= limit;
  }

  /// CART MANAGEMENT
  void _initializeCartStreamListener() {
    if (_cartSubscription != null) return;

    _cartSubscription = cartProvider.cartStream.listen((event) {
      HomeProvider.cartItem.clear();
      HomeProvider.cartItem.addAll(event);

      // Rebuild _serverCartQuantities from local cart so changes from
      // other screens (e.g. cart screen removal) are reflected immediately.
      _serverCartQuantities.clear();
      for (final item in event) {
        final id = (item.id ?? '').split('~').first;
        if (id.isEmpty) continue;
        final qty = item.quantity ?? 0;
        if (qty > 0) {
          _serverCartQuantities[id] = (_serverCartQuantities[id] ?? 0) + qty;
        }
      }

      notifyListeners();
    });

    _syncServerCart();
  }

  Future<void> _syncServerCart() async {
    final version = ++_cartSyncVersion;

    try {
      final isLoggedIn = await SqlStorageConst.isUserLoggedIn();
      if (!isLoggedIn) {
        _serverCartQuantities.clear();
        return;
      }

      final customerId = int.tryParse(await SqlStorageConst.getUserId() ?? '');
      if (customerId == null) return;

      final cart = await CartApiService.getCart(customerId);
      if (cart == null) return;

      // Ignore stale responses
      if (version != _cartSyncVersion) return;

      _serverCartQuantities
        ..clear()
        ..addEntries(
          cart.items.map(
            (item) => MapEntry(item.productId.toString(), item.quantity),
          ),
        );

      // Convert server cart items to CartProductModel and load into local cart
      final List<CartProductModel> serverCartItems = [];
      final currentLocalItems = List<CartProductModel>.from(
        HomeProvider.cartItem,
      );

      for (final item in cart.items) {
        final unitPrice = item.quantity > 0
            ? item.totalPrice / item.quantity
            : 0.0;

        final itemId = item.variantOptionId != null
            ? '${item.productId}~${item.variantOptionId}'
            : item.productId.toString();

        CartProductModel? existingLocal;
        try {
          existingLocal = currentLocalItems.firstWhere(
            (e) =>
                e.id == itemId ||
                (item.variantOptionId != null &&
                    (e.id == '${item.productId}~${item.variantOptionId}' ||
                        e.variantInfo?.variantId ==
                            item.variantOptionId.toString())),
          );
        } catch (_) {
          existingLocal = null;
        }

        ProductModel? matchedProduct;
        try {
          matchedProduct = productList.firstWhere(
            (p) => p.id != null && p.id.toString() == item.productId.toString(),
          );
        } catch (_) {
          matchedProduct = null;
        }

        String? addonName;
        String? optionName;

        if (item.variantOptionId != null && matchedProduct != null) {
          final vId = item.variantOptionId.toString();
          // Check add-ons
          if (matchedProduct.addOnsOptionId != null) {
            final idx = matchedProduct.addOnsOptionId!.indexOf(vId);
            if (idx >= 0 && idx < (matchedProduct.addOnsTitle?.length ?? 0)) {
              addonName = matchedProduct.addOnsTitle![idx]?.toString();
            }
          }
          // Check options
          if (addonName == null && matchedProduct.options != null) {
            for (final opt in matchedProduct.options!) {
              if (opt.variantId?.toString() == vId ||
                  opt.id?.toString() == vId) {
                optionName = opt.variantName ?? opt.title;
                break;
              }
            }
          }
          // Check itemAttribute variants
          if (addonName == null &&
              optionName == null &&
              matchedProduct.itemAttribute?.variants != null) {
            for (final v in matchedProduct.itemAttribute!.variants!) {
              if (v.variantId?.toString() == vId) {
                optionName = v.variantSku;
                break;
              }
            }
          }
        }

        final resolvedAddonOrOptionName = addonName ?? optionName;

        // Resolve photo
        String? resolvedPhoto;
        if (item.productImage != null && item.productImage!.trim().isNotEmpty) {
          resolvedPhoto = item.productImage;
        } else if (existingLocal?.photo != null &&
            existingLocal!.photo!.trim().isNotEmpty) {
          resolvedPhoto = existingLocal.photo;
        } else if (matchedProduct?.photo != null &&
            matchedProduct!.photo!.trim().isNotEmpty) {
          resolvedPhoto = matchedProduct.photo;
        }

        // Resolve extras
        List<dynamic>? resolvedExtras = existingLocal?.extras;
        if ((resolvedExtras == null || resolvedExtras.isEmpty) &&
            addonName != null) {
          resolvedExtras = [addonName];
        }

        // Resolve selectedOption
        Map<String, dynamic>? resolvedSelectedOption =
            existingLocal?.selectedOption;
        if (resolvedSelectedOption == null &&
            resolvedAddonOrOptionName != null) {
          resolvedSelectedOption = {
            'title': resolvedAddonOrOptionName,
            'option_title': resolvedAddonOrOptionName,
          };
        }

        // Resolve variantInfo
        VariantInfo? resolvedVariantInfo;
        if (item.variantOptionId != null) {
          final vIdStr = item.variantOptionId.toString();
          String? sku = existingLocal?.variantInfo?.variantSku;
          dynamic options = existingLocal?.variantInfo?.variantOptions;
          String? vImg = existingLocal?.variantInfo?.variantImage;

          if ((sku == null || sku.isEmpty) &&
              resolvedAddonOrOptionName != null) {
            sku = resolvedAddonOrOptionName;
          }
          if (options == null && resolvedAddonOrOptionName != null) {
            options = {'option': resolvedAddonOrOptionName};
          }

          resolvedVariantInfo = VariantInfo(
            variantId: vIdStr,
            variantPrice: unitPrice.toStringAsFixed(2),
            variantSku: sku,
            variantImage: vImg,
            variantOptions: options,
          );
        } else {
          resolvedVariantInfo = existingLocal?.variantInfo;
        }

        // Resolve name
        String resolvedName = item.productName;
        if (existingLocal?.name != null && existingLocal!.name!.isNotEmpty) {
          resolvedName = existingLocal.name!;
        } else if (addonName != null && !item.productName.contains(addonName)) {
          resolvedName = '${item.productName} ($addonName)';
        } else if (optionName != null &&
            !item.productName.contains(optionName)) {
          resolvedName = '${item.productName} ($optionName)';
        }

        final cartProduct = CartProductModel(
          id: itemId,
          name: resolvedName,
          photo: resolvedPhoto,
          price: unitPrice.toStringAsFixed(2),
          discountPrice: existingLocal?.discountPrice ?? '0.0',
          merchantPrice: existingLocal?.merchantPrice,
          vendorID: cart.outletId?.toString() ?? existingLocal?.vendorID,
          vendorName: existingLocal?.vendorName,
          quantity: item.quantity,
          extrasPrice: existingLocal?.extrasPrice,
          extras: resolvedExtras,
          variantInfo: resolvedVariantInfo,
          promoId: existingLocal?.promoId,
          selectedOption: resolvedSelectedOption,
        );
        serverCartItems.add(cartProduct);
      }

      // Push through CartProvider stream so cart screen picks it up
      cartProvider.loadServerItems(serverCartItems);

      notifyListeners();
    } catch (e) {
      debugPrint('_syncServerCart: $e');
    }
  }

  /// FIXED: calculatePrice method - No VariantInfo type issues
  String calculatePrice(ProductModel productModel) {
    double variantPrice = 0;
    double adOnsPrice = 0;

    // Calculate variant price
    if (productModel.itemAttribute != null &&
        productModel.itemAttribute!.variants != null &&
        productModel.itemAttribute!.variants!.isNotEmpty) {
      // Find matching variant
      final matchedVariants = productModel.itemAttribute!.variants!
          .where((v) => v.variantSku == selectedVariants.join('-'))
          .toList();

      if (matchedVariants.isNotEmpty) {
        final variant = matchedVariants.first;
        // Assuming variant has a variantPrice property
        final priceStr = variant.variantPrice ?? '0';
        variantPrice = double.parse(
          Constant.productCommissionPrice(vendorModel, priceStr),
        );
      } else {
        // Default to first variant if no match
        final firstVariant = productModel.itemAttribute!.variants!.first;
        final priceStr = firstVariant.variantPrice ?? '0';
        variantPrice = double.parse(
          Constant.productCommissionPrice(vendorModel, priceStr),
        );
      }
    } else {
      // No variants, use product price
      final price = double.parse(
        Constant.productCommissionPrice(
          vendorModel,
          productModel.price.toString(),
        ),
      );

      final disPrice = double.tryParse(productModel.disPrice ?? '0') ?? 0;
      variantPrice = disPrice > 0 && disPrice < price ? disPrice : price;
    }

    // Calculate add-ons price
    if (productModel.addOnsPrice != null &&
        productModel.addOnsTitle != null &&
        selectedAddOns.isNotEmpty) {
      for (int i = 0; i < productModel.addOnsTitle!.length; i++) {
        if (i < productModel.addOnsPrice!.length &&
            selectedAddOns.contains(productModel.addOnsTitle![i])) {
          final addonPrice =
              double.tryParse(
                Constant.productCommissionPrice(
                  vendorModel,
                  productModel.addOnsPrice![i].toString(),
                ),
              ) ??
              0;
          adOnsPrice += addonPrice;
        }
      }
    }

    final total = (variantPrice * quantity) + adOnsPrice;
    return total.toStringAsFixed(2);
  }

  bool get isGroupOrderMode =>
      activeGroupOrderInvitationId != null &&
      activeGroupOrderHostCustomerId != null;

  int productQuantityInCart(String productId) {
    if (productId.isEmpty) return 0;

    if (isGroupOrderMode) {
      return GroupOrderSession.instance.quantityFor(productId);
    }

    final baseId = productId.split('~').first;

    // Local cart quantity (UI source of truth)
    final localQty = HomeProvider.cartItem
        .where(
          (item) =>
              item.id != null &&
              (item.id == productId || item.id!.startsWith('$productId~')),
        )
        .fold<int>(0, (sum, item) => sum + (item.quantity ?? 0));

    if (localQty > 0) {
      return localQty;
    }

    // Only fallback to server cart if local cart is completely empty (initial load)
    if (HomeProvider.cartItem.isEmpty) {
      return _serverCartQuantities[baseId] ?? 0;
    }

    return 0;
  }

  bool isProductInCart(String productId) =>
      productQuantityInCart(productId) > 0;

  int? _resolveNumericProductId(ProductModel productModel) {
    final candidates = <String?>[productModel.id];
    for (final candidate in candidates) {
      final raw = candidate?.split('~').first.trim() ?? '';
      final parsed = int.tryParse(raw);
      if (parsed != null) return parsed;
    }
    return null;
  }

  // Future<void> _addToGroupCart({
  //   required ProductModel productModel,
  //   required String price,
  //   required int quantity,
  //   List<VariantInfo>? variantInfos,
  // }) async {
  //   final invitationId = activeGroupOrderInvitationId;
  //   if (invitationId == null) {
  //     ShowToastDialog.showToast('Group order session expired');
  //     return;
  //   }
  //
  //   final customerId = int.tryParse(await SqlStorageConst.getUserId() ?? '');
  //   final productId = _resolveNumericProductId(productModel);
  //   if (customerId == null || productId == null) {
  //     ShowToastDialog.showToast('Unable to add item to group cart');
  //     return;
  //   }
  //
  //   final merchantUnitPrice =
  //       double.tryParse(
  //         variantInfo?.variantOptions is Map
  //             ? (variantInfo!.variantOptions as Map)['merchant_price']
  //                       ?.toString() ??
  //                   ''
  //             : productModel.merchantPrice ?? productModel.price ?? '0',
  //       ) ??
  //       0;
  //   final onlineUnitPrice = double.tryParse(price) ?? 0;
  //
  //   debugPrint(
  //     '[GroupOrder] addItemsToGroupCart invitation=$invitationId '
  //     'customer=$customerId product=$productId qty=$quantity',
  //   );
  //
  //   final result = await GroupOrderApiService.addItemsToGroupCart(
  //     groupOrderInvitationId: invitationId,
  //     customerId: customerId,
  //     productId: productId,
  //     quantity: quantity,
  //     merchantUnitPrice: merchantUnitPrice,
  //     onlineUnitPrice: onlineUnitPrice,
  //     createdBy: customerId,
  //   );
  //
  //   if (result == null || !result.success) {
  //     ShowToastDialog.showToast(
  //       result?.statusMsg ?? 'Failed to add item to group cart',
  //     );
  //     return;
  //   }
  //
  //   GroupOrderSession.instance.incrementProduct(
  //     productModel.id?.split('~').first ?? productId.toString(),
  //     quantity,
  //   );
  //   ShowToastDialog.showToast(result.statusMsg);
  //   notifyListeners();
  // }

  /// ADD TO CART METHOD - Fixed variant handling
  // Future<void> addToCart({
  //   required ProductModel productModel,
  //   required String price,
  //   required String discountPrice,
  //   required bool isIncrement,
  //   required int quantity,
  //   List<VariantInfo>? variantInfo,
  // }) async {
  //   if (isGroupOrderMode) {
  //     if (!isIncrement) {
  //       ShowToastDialog.showToast(
  //         'Remove items from the group cart is not supported yet',
  //       );
  //       return;
  //     }
  //
  //     // await _addToGroupCart(
  //     //   productModel: productModel,
  //     //   price: price,
  //     //   quantity: quantity,
  //     //   variantInfo: variantInfo,
  //     // );
  //     return;
  //   }
  //
  //   final productId = productModel.id?.toString() ?? '';
  //   final vendorId = vendorModel.id?.toString() ?? '';
  //
  //   // Optimistically update UI before API round-trip
  //   final baseId = productId.split('~').first;
  //   final previousQty = _serverCartQuantities[baseId];
  //
  //   if (quantity <= 0) {
  //     _serverCartQuantities.remove(baseId);
  //   } else {
  //     _serverCartQuantities[baseId] = quantity;
  //   }
  //
  //   // Check promotion limits for increment
  //   if (isIncrement) {
  //     final cacheKey = '$productId-$vendorId';
  //
  //     final promo =
  //         _promotionDataCache[cacheKey] ??
  //         PromotionalCacheService.getCachedPromotionalData(productId, vendorId);
  //
  //     if (promo != null) {
  //       final isAllowed = isPromotionalItemQuantityAllowed(
  //         productId,
  //         vendorId,
  //         quantity,
  //       );
  //
  //       if (!isAllowed) {
  //         // Revert optimistic update
  //         if (previousQty != null) {
  //           _serverCartQuantities[baseId] = previousQty;
  //         } else {
  //           _serverCartQuantities.remove(baseId);
  //         }
  //
  //         notifyListeners();
  //
  //         final limit = getPromotionalItemLimit(productId, vendorId);
  //
  //         ShowToastDialog.showToast(
  //           "Maximum $limit items allowed for this promotional offer".tr,
  //         );
  //
  //         return;
  //       }
  //     }
  //   }
  //
  //   final CartProductModel cartProductModel = CartProductModel();
  //
  //   String adOnsPrice = "0";
  //
  //   // ------------------------------------------------------------
  //   // Calculate add-ons price
  //   // ------------------------------------------------------------
  //   if (productModel.addOnsPrice != null &&
  //       productModel.addOnsTitle != null &&
  //       selectedAddOns.isNotEmpty) {
  //     for (int i = 0; i < productModel.addOnsTitle!.length; i++) {
  //       if (i < productModel.addOnsPrice!.length &&
  //           selectedAddOns.contains(productModel.addOnsTitle![i]) &&
  //           productModel.addOnsPrice![i] != '0') {
  //         final addonPrice =
  //             double.tryParse(
  //               Constant.productCommissionPrice(
  //                 vendorModel,
  //                 productModel.addOnsPrice![i].toString(),
  //               ),
  //             ) ??
  //             0;
  //
  //         adOnsPrice = (double.parse(adOnsPrice) + addonPrice).toString();
  //       }
  //     }
  //   }
  //
  //   // ------------------------------------------------------------
  //   // Build cart product model
  //   // ------------------------------------------------------------
  //   // ------------------------------------------------------------
  //   // Resolve IDs
  //   // ------------------------------------------------------------
  //   final customerId = int.tryParse(await SqlStorageConst.getUserId() ?? '');
  //
  //   final numericProductId = _resolveNumericProductId(productModel);
  //
  //   final outletId = int.tryParse(vendorId);
  //
  //   // ------------------------------------------------------------
  //   // Build API variants
  //   // ------------------------------------------------------------
  //   final List<Map<String, dynamic>> apiVariants = [];
  //
  //   final bool productHasVariants =
  //       (productModel.itemAttribute != null &&
  //           productModel.itemAttribute!.attributes != null &&
  //           productModel.itemAttribute!.attributes!.isNotEmpty) ||
  //       (productModel.options != null && productModel.options!.isNotEmpty);
  //
  //   if (variantInfo != null && variantInfo.isNotEmpty) {
  //     for (final variant in variantInfo) {
  //       final int? variantOptionId = int.tryParse(variant.variantId ?? '');
  //
  //       if (variantOptionId == null) {
  //         debugPrint('[addToCart] Invalid variant ID: ${variant.variantId}');
  //         continue;
  //       }
  //
  //       final double unitPrice =
  //           double.tryParse(variant.variantPrice ?? price) ?? 0;
  //
  //       apiVariants.add({
  //         'variantOptionId': variantOptionId,
  //         'quantity': quantity,
  //         'unitPrice': unitPrice,
  //       });
  //     }
  //   } else if (productHasVariants) {
  //     debugPrint(
  //       '[addToCart] Product has variants but no variantInfo passed – '
  //       'using local cart only',
  //     );
  //   }
  //
  //   // ------------------------------------------------------------
  //   // Debug
  //   // ------------------------------------------------------------
  //   debugPrint('[addToCart] customerId=$customerId');
  //   debugPrint('[addToCart] productId=$numericProductId');
  //   debugPrint('[addToCart] outletId=$outletId');
  //   debugPrint('[addToCart] apiVariants=$apiVariants');
  //
  //   // ------------------------------------------------------------
  //   // Update server cart
  //   // ------------------------------------------------------------
  //   if (customerId != null && numericProductId != null && outletId != null) {
  //     if (apiVariants.isEmpty) {
  //       debugPrint(
  //         '[addToCart] No variants built – skipping server API, using local cart',
  //       );
  //     } else {
  //       final apiSuccess = await CartApiService.updateCart(
  //         customerId: customerId,
  //         outletId: outletId,
  //         productId: numericProductId,
  //         variants: apiVariants,
  //       );
  //
  //       if (!apiSuccess) {
  //         // Revert optimistic update
  //         if (previousQty != null) {
  //           _serverCartQuantities[baseId] = previousQty;
  //         } else {
  //           _serverCartQuantities.remove(baseId);
  //         }
  //
  //         notifyListeners();
  //
  //         ShowToastDialog.showToast('Failed to update cart'.tr);
  //
  //         return;
  //       }
  //
  //       // Sync server cart in background
  //       Future.microtask(_syncServerCart);
  //
  //       if (isIncrement) {
  //         ShowToastDialog.showToast('Item added to cart'.tr);
  //       }
  //     }
  //   } else {
  //     debugPrint(
  //       '[addToCart] API skipped: '
  //       'customerId=$customerId, '
  //       'productId=$numericProductId, '
  //       'outletId=$outletId',
  //     );
  //   }
  //   // ------------------------------------------------------------
  //   // Keep local cart in sync for checkout
  //   // ------------------------------------------------------------
  //   if (isIncrement) {
  //     await cartProvider.addToCart(Get.context!, cartProductModel, quantity);
  //   } else {
  //     await cartProvider.removeFromCart(cartProductModel, quantity);
  //   }
  //
  //   notifyListeners();
  // }

  Future<void> addToCart({
    required ProductModel productModel,
    required String price,
    required String discountPrice,
    required bool isIncrement,
    required int quantity,
    List<VariantInfo>? variantInfo,
  }) async {
    // ------------------------------------------------------------
    // GROUP ORDER MODE
    // ------------------------------------------------------------
    if (isGroupOrderMode) {
      if (!isIncrement) {
        ShowToastDialog.showToast(
          'Remove items from the group cart is not supported yet',
        );
        return;
      }

      // await _addToGroupCart(
      //   productModel: productModel,
      //   price: price,
      //   quantity: quantity,
      //   variantInfo: variantInfo,
      // );

      return;
    }

    // ------------------------------------------------------------
    // RESOLVE IDS
    // ------------------------------------------------------------
    final productId = productModel.id?.toString() ?? '';
    final vendorId =
        (productModel.vendorID != null && productModel.vendorID!.isNotEmpty)
        ? productModel.vendorID!
        : (vendorModel.id?.toString() ?? '');

    final baseId = productId.split('~').first;

    final customerId = int.tryParse(await SqlStorageConst.getUserId() ?? '');

    final numericProductId = _resolveNumericProductId(productModel);

    final outletId =
        int.tryParse(vendorId) ??
        int.tryParse(vendorModel.id?.toString() ?? '');

    // ------------------------------------------------------------
    // OPTIMISTIC SERVER CART QUANTITY UPDATE
    // ------------------------------------------------------------
    final previousQty = _serverCartQuantities[baseId];

    if (quantity <= 0) {
      _serverCartQuantities.remove(baseId);
    } else {
      _serverCartQuantities[baseId] = quantity;
    }

    // ------------------------------------------------------------
    // CHECK PROMOTION LIMITS
    // ------------------------------------------------------------
    if (isIncrement) {
      final cacheKey = '$productId-$vendorId';

      final promo =
          _promotionDataCache[cacheKey] ??
          PromotionalCacheService.getCachedPromotionalData(productId, vendorId);

      if (promo != null) {
        final isAllowed = isPromotionalItemQuantityAllowed(
          productId,
          vendorId,
          quantity,
        );

        if (!isAllowed) {
          // Revert optimistic update
          if (previousQty != null) {
            _serverCartQuantities[baseId] = previousQty;
          } else {
            _serverCartQuantities.remove(baseId);
          }

          notifyListeners();

          final limit = getPromotionalItemLimit(productId, vendorId);

          ShowToastDialog.showToast(
            "Maximum $limit items allowed for this promotional offer".tr,
          );

          return;
        }
      }
    }

    // ------------------------------------------------------------
    // CALCULATE ADD-ONS PRICE
    // ------------------------------------------------------------
    String adOnsPrice = "0";

    if (productModel.addOnsPrice != null &&
        productModel.addOnsTitle != null &&
        selectedAddOns.isNotEmpty) {
      for (int i = 0; i < productModel.addOnsTitle!.length; i++) {
        if (i < productModel.addOnsPrice!.length &&
            selectedAddOns.contains(productModel.addOnsTitle![i]) &&
            productModel.addOnsPrice![i] != '0') {
          final addonPrice =
              double.tryParse(
                Constant.productCommissionPrice(
                  vendorModel,
                  productModel.addOnsPrice![i].toString(),
                ),
              ) ??
              0;

          adOnsPrice = (double.parse(adOnsPrice) + addonPrice).toString();
        }
      }
    }

    // ------------------------------------------------------------
    // CHECK WHETHER PRODUCT HAS VARIANTS
    // ------------------------------------------------------------
    final bool productHasVariants =
        (productModel.itemAttribute != null &&
            productModel.itemAttribute!.attributes != null &&
            productModel.itemAttribute!.attributes!.isNotEmpty) ||
        (productModel.options != null && productModel.options!.isNotEmpty);

    // ------------------------------------------------------------
    // BUILD API VARIANTS
    // ------------------------------------------------------------
    final List<Map<String, dynamic>> apiVariants = [];

    if (variantInfo != null && variantInfo.isNotEmpty) {
      for (final variant in variantInfo) {
        final int? variantOptionId = int.tryParse(variant.variantId ?? '');

        if (variantOptionId == null) {
          debugPrint('[addToCart] Invalid variant ID: ${variant.variantId}');
          continue;
        }

        final double unitPrice =
            double.tryParse(variant.variantPrice ?? price) ?? 0;

        apiVariants.add({
          'variantOptionId': variantOptionId,
          'quantity': quantity >= 1 ? quantity : 1,
          'unitPrice': unitPrice,
        });
      }
    } else if (!productHasVariants) {
      // For simple products without variants, always include the base product first
      final double unitPrice = double.tryParse(price) ?? 0;
      apiVariants.add({
        'quantity': quantity >= 1 ? quantity : 1,
        'unitPrice': unitPrice,
      });
    }

    // If product has variants, require at least one variant selected
    // before allowing addons to be added
    if (productHasVariants &&
        productModel.addOnsTitle != null &&
        productModel.addOnsTitle!.isNotEmpty &&
        productModel.addOnsPrice != null) {
      if (selectedVariants.isEmpty &&
          (variantInfo == null || variantInfo.isEmpty)) {
        debugPrint(
          '[addToCart] Cannot add addons: No variant selected for product with variants',
        );
        ShowToastDialog.showToast(
          'Please select at least one variant before adding addons'.tr,
        );
        selectedAddOns.clear();
        notifyListeners();
        return;
      }
    }

    // Add add-ons to apiVariants (only alongside a product or variant)
    if (productModel.addOnsTitle != null &&
        productModel.addOnsTitle!.isNotEmpty &&
        productModel.addOnsPrice != null) {
      for (int i = 0; i < productModel.addOnsTitle!.length; i++) {
        if (selectedAddOns.contains(productModel.addOnsTitle![i]) &&
            i < productModel.addOnsPrice!.length) {
          // Use the add-on's option ID from the preserved list
          final String? variantOptionId = productModel.addOnsOptionId
              ?.elementAtOrNull(i);

          if (variantOptionId == null || variantOptionId.isEmpty) {
            debugPrint(
              '[addToCart] Add-on has no variant option ID at index $i: '
              '${productModel.addOnsTitle![i]}',
            );
            continue;
          }

          final int? variantOptionIdInt = int.tryParse(variantOptionId);

          if (variantOptionIdInt == null) {
            debugPrint(
              '[addToCart] Invalid variant option ID for add-on: $variantOptionId',
            );
            continue;
          }

          final double unitPrice =
              double.tryParse(
                Constant.productCommissionPrice(
                  vendorModel,
                  productModel.addOnsPrice![i].toString(),
                ),
              ) ??
              0;

          apiVariants.add({
            'variantOptionId': variantOptionIdInt,
            'quantity': 1,
            'unitPrice': unitPrice,
          });
        }
      }
    }

    if (apiVariants.isEmpty) {
      final double unitPrice = double.tryParse(price) ?? 0;
      apiVariants.add({
        'quantity': quantity >= 1 ? quantity : 1,
        'unitPrice': unitPrice,
      });
    }

    // ------------------------------------------------------------
    // DEBUG
    // ------------------------------------------------------------
    debugPrint('==========================================');
    debugPrint('[addToCart] customerId=$customerId');
    debugPrint('[addToCart] productId=$numericProductId');
    debugPrint('[addToCart] outletId=$outletId');
    debugPrint('[addToCart] productHasVariants=$productHasVariants');
    debugPrint('[addToCart] variantInfo=$variantInfo');
    debugPrint('[addToCart] apiVariants=$apiVariants');
    debugPrint('[addToCart] price=$price');
    debugPrint('[addToCart] discountPrice=$discountPrice');
    debugPrint('[addToCart] quantity=$quantity');
    debugPrint('==========================================');

    // ------------------------------------------------------------
    // UPDATE SERVER CART
    // ------------------------------------------------------------
    if (customerId != null && numericProductId != null && outletId != null) {
      debugPrint('[addToCart] Calling CartApiService.updateCart...');

      final apiSuccess = await CartApiService.updateCart(
        customerId: customerId,
        outletId: outletId,
        productId: numericProductId,
        variants: apiVariants,
      );

      if (!apiSuccess) {
        debugPrint('[addToCart] Server API failed');

        // Revert optimistic update
        if (previousQty != null) {
          _serverCartQuantities[baseId] = previousQty;
        } else {
          _serverCartQuantities.remove(baseId);
        }

        notifyListeners();

        ShowToastDialog.showToast('Failed to update cart'.tr);

        return;
      }

      debugPrint('[addToCart] Server API success');

      // ----------------------------------------------------------
      // SYNC SERVER CART
      // ----------------------------------------------------------
      Future.microtask(_syncServerCart);

      if (isIncrement) {
        ShowToastDialog.showToast('Item added to cart'.tr);
      }
    } else {
      debugPrint(
        '[addToCart] API skipped because IDs are invalid: '
        'customerId=$customerId, '
        'productId=$numericProductId, '
        'outletId=$outletId',
      );
    }

    // ------------------------------------------------------------
    // BUILD LOCAL CART MODEL
    // ------------------------------------------------------------
    CartProductModel? existingCartProduct;
    try {
      existingCartProduct = HomeProvider.cartItem.firstWhere(
        (item) =>
            item.id != null &&
            (item.id == productId ||
                item.id!.startsWith('$productId~') ||
                (numericProductId != null &&
                    (item.id == numericProductId.toString() ||
                        item.id!.startsWith('$numericProductId~')))),
      );
    } catch (_) {
      existingCartProduct = null;
    }

    final String resolvedVendorId =
        (productModel.vendorID != null && productModel.vendorID!.isNotEmpty)
        ? productModel.vendorID!
        : (vendorModel.id != null && vendorModel.id!.isNotEmpty
              ? vendorModel.id!
              : (outletId != null && outletId > 0 ? outletId.toString() : ''));

    final List<dynamic> currentAddons = List<dynamic>.from(selectedAddOns);

    final CartProductModel cartProductModel =
        existingCartProduct ??
        (CartProductModel()
          ..id = productId.isNotEmpty
              ? productId
              : (numericProductId?.toString() ?? '')
          ..name = productModel.name ?? ""
          ..photo = productModel.photo
          ..price = price
          ..discountPrice = discountPrice
          ..quantity = quantity
          ..vendorID = resolvedVendorId);

    if (existingCartProduct != null) {
      cartProductModel.quantity = quantity;
      cartProductModel.price = price;
      cartProductModel.discountPrice = discountPrice;
      if (cartProductModel.vendorID == null ||
          cartProductModel.vendorID!.isEmpty ||
          cartProductModel.vendorID == '0') {
        cartProductModel.vendorID = resolvedVendorId;
      }
    }

    if (currentAddons.isNotEmpty) {
      cartProductModel.extras = currentAddons;
      cartProductModel.extrasPrice = adOnsPrice;
    }

    if (variantInfo != null && variantInfo.isNotEmpty) {
      cartProductModel.variantInfo = variantInfo.first;
    }

    // ------------------------------------------------------------
    // LOCAL CART
    // ------------------------------------------------------------
    if (isIncrement) {
      debugPrint('[addToCart] Adding item to local cart');

      await cartProvider.addToCart(Get.context!, cartProductModel, quantity);

      // Reset selection state after adding
      selectedAddOns.clear();
      selectedVariants.clear();
      selectedIndexVariants.clear();
      selectedIndexArray.clear();
    } else {
      debugPrint('[addToCart] Removing item from local cart');

      await cartProvider.removeFromCart(cartProductModel, quantity);
    }

    // ------------------------------------------------------------
    // NOTIFY UI
    // ------------------------------------------------------------
    notifyListeners();

    debugPrint('[addToCart] Completed');
  }

  /// ADD/REMOVE PRODUCT FUNCTION
  void addProductAndRemoveProductFunction({
    required ProductModel productModel,
    required String price,
    required String disPrice,
  }) {
    final productId = productModel.id?.toString() ?? '';
    final vendorId = productModel.vendorID ?? '';

    final bool hasItemAttributes =
        productModel.itemAttribute != null &&
        productModel.itemAttribute!.attributes != null &&
        productModel.itemAttribute!.attributes!.isNotEmpty;
    final bool hasOptions =
        productModel.options != null && productModel.options!.isNotEmpty;

    if (hasItemAttributes || hasOptions) {
      debugPrint(
        '[addProductAndRemoveProductFunction] Product $productId has variants – '
        'must go through selection UI',
      );
      ShowToastDialog.showToast('Please select a variant'.tr);
      return;
    }

    // Check stock
    if ((productModel.quantity ?? 0) != -1 &&
        (productModel.quantity ?? 0) < 1) {
      ShowToastDialog.showToast("Out of stock".tr);
      return;
    }

    // Check promotion limits
    final promo = getActivePromotionForProduct(
      productId: productId,
      restaurantId: vendorId,
    );

    if (promo != null) {
      final isAllowed = isPromotionalItemQuantityAllowed(
        productId,
        vendorId,
        1,
      );
      if (!isAllowed) {
        final limit = getPromotionalItemLimit(productId, vendorId);
        ShowToastDialog.showToast(
          "Maximum $limit items allowed for this promotional offer".tr,
        );
        return;
      }
    }

    // Calculate final prices
    String finalPrice = price;
    String finalDiscountPrice = disPrice;
    if (promo != null) {
      finalPrice = (promo['special_price'] as num).toString();
      finalDiscountPrice = Constant.productCommissionPrice(
        vendorModel,
        productModel.price.toString(),
      );
    }

    // Add to cart
    addToCart(
      productModel: productModel,
      price: finalPrice,
      discountPrice: finalDiscountPrice,
      isIncrement: true,
      quantity: 1,
    );
  }

  /// SCROLL METHODS
  void scrollToCategory(int index) {
    expandCategory(index);

    final categoryKey = _getCategoryKey(index);
    if (categoryKeys.containsKey(categoryKey)) {
      final ctx = categoryKeys[categoryKey]!.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
        return;
      }
    }

    // Fallback: parent CustomScrollView controller
    if (!scrollController.hasClients) return;

    double position = 0;
    for (int i = 0; i < index && i < vendorCategoryList.length; i++) {
      final products = getProductsByCategory(
        vendorCategoryList[i].categoryId.toString(),
      );
      position += 60.0;
      if (isCategoryExpanded(i)) {
        position += products.length * 100.0;
      }
    }

    scrollController.animateTo(
      position,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
    );
  }

  void scrollToProductAfterLoad() {
    if (_scrollToProductId != null && _shouldScrollToProduct) {
      Future.delayed(const Duration(milliseconds: 300), () {
        scrollToProduct(_scrollToProductId!);
        _shouldScrollToProduct = false;
      });
    }
  }

  void scrollToProduct(String productId) {
    if (!scrollController.hasClients) return;

    final index = productList.indexWhere((p) => p.id == productId);
    if (index != -1) {
      final position = (index * 120.0).clamp(0.0, double.infinity);
      scrollController.animateTo(
        position,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
    }
  }

  /// SLIDER ANIMATION
  void animateSlider() {
    _sliderTimer?.cancel();

    if (vendorModel.photo == null || vendorModel.photo!.isEmpty) return;

    _sliderTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!pageController.hasClients) {
        timer.cancel();
        _sliderTimer = null;
        return;
      }

      if (currentPage < vendorModel.photo!.length - 1) {
        currentPage++;
      } else {
        currentPage = 0;
      }

      try {
        pageController.animateToPage(
          currentPage,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeIn,
        );
      } catch (e) {
        timer.cancel();
        _sliderTimer = null;
      }
    });
  }

  /// UTILITY METHODS
  Future<void> loadProductsViaAPI() async {
    return await PerformanceMonitor.monitorOperation(
      'loadProductsViaAPI',
      () async {
        final restaurantId = vendorModel.id?.trim();
        if (!RestaurantApiHelper.isValidOutletId(restaurantId)) {
          debugPrint(
            'loadProductsViaAPI skipped: invalid restaurant id="$restaurantId"',
          );
          return;
        }

        productsLoading = true;
        notifyListeners();

        try {
          final apiData = await RestaurantApiHelper.getRestaurantProducts(
            restaurantId: restaurantId!,
            search: searchEditingController.text.isNotEmpty
                ? searchEditingController.text
                : null,
            isVeg: isVag,
            isNonVeg: isNonVag,
            offerOnly: isOfferFilter,
          );

          final outletDetails = _applyOutletDetails(apiData);

          vendorCategoryList = outletDetails.vendorCategories;
          allProductList = outletDetails.allProducts;
          productList = List<ProductModel>.from(allProductList);

          // Load promotions in background
          // _loadAllPromotionsForRestaurant();

          _hasInitialData = true;
          _buildCategoryProductMapping();
        } catch (e) {
          debugPrint('❌ Error loading products: $e');

          allProductList = [];
          productList = [];
          vendorCategoryList = [];
        } finally {
          productsLoading = false;
          notifyListeners();
        }
      },
    );
  }

  // Future<void> _loadAttributes() async {
  //   try {
  //     final result = await FireStoreUtils.getAttributes();
  //     if (result != null) {
  //       attributesList = result;
  //     } else {
  //       attributesList = [];
  //     }
  //   } catch (e) {
  //     debugPrint('❌ Error loading attributes: $e');
  //     attributesList = [];
  //   }
  // }

  bool canAcceptOrders() => RestaurantStatusUtils.canAcceptOrders(vendorModel);

  Map<String, dynamic> getRestaurantStatusInfo() {
    final isOpen = canAcceptOrders();
    return {
      'isOpen': isOpen,
      'statusText': isOpen ? 'OPEN' : 'CLOSED',
      'statusColor': isOpen ? Colors.green : Colors.red,
      'statusIcon': isOpen ? Icons.check_circle : Icons.lock,
      'reason': isOpen ? 'Restaurant is open' : 'Restaurant is closed',
      'withinWorkingHours': isOpen,
      'hasWorkingHours': vendorModel.outletTimings?.isNotEmpty ?? false,
    };
  }

  /// DISPOSE
  @override
  void dispose() {
    _cartSubscription?.cancel();
    _sliderTimer?.cancel();
    _searchDebounceTimer?.cancel();
    searchEditingController.dispose();
    scrollController.dispose();
    scrollControllerProduct.dispose();
    pageController.dispose();
    super.dispose();
  }
}
