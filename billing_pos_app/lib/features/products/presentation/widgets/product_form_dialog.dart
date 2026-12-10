import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:billing_pos_app/core/theme/app_colors.dart";
import "package:billing_pos_app/shared/widgets/app_button.dart";
import "package:billing_pos_app/shared/widgets/app_image_upload_picker.dart";
import "package:billing_pos_app/shared/widgets/app_text_field.dart";
import "package:billing_pos_app/features/products/models/product_model.dart";
import "package:billing_pos_app/features/categories/presentation/category_state.dart";
import "package:billing_pos_app/features/gst/models/gst_models.dart";
import "package:billing_pos_app/features/gst/presentation/gst_state.dart";
import "../product_state.dart";

class ProductFormDialog extends ConsumerStatefulWidget {
  final ProductModel? product;

  const ProductFormDialog({super.key, this.product});

  @override
  ConsumerState<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _priceController;
  late TextEditingController _sellingPriceController;
  late TextEditingController _descController;
  late TextEditingController _hsnController;
  late TextEditingController _imageUrlController;

  int? _selectedCategoryId;
  int? _selectedTaxId;
  double _selectedTaxPercentage = 0.0;
  bool _isAvailable = true;
  bool _isSubmitting = false;
  bool _isSyncingPrice = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(categoryNotifierProvider.notifier).loadCategories();
      ref.read(gstNotifierProvider.notifier).loadAll();
    });
    final p = widget.product;
    _nameController = TextEditingController(text: p?.productName ?? "");
    _selectedTaxId = p?.taxId;
    _selectedTaxPercentage = p?.taxPercentage ?? 0.0;
    final baseAmount = p?.sellingPrice ?? 0.0;
    final totalSellingPrice = baseAmount * (1 + (_selectedTaxPercentage / 100.0));
    _priceController = TextEditingController(
      text: p != null ? baseAmount.toStringAsFixed(2) : "",
    );
    _sellingPriceController = TextEditingController(
      text: p != null ? totalSellingPrice.toStringAsFixed(2) : "",
    );
    _descController = TextEditingController(text: p?.description ?? "");
    _hsnController = TextEditingController(text: p?.hsnCode ?? "");
    _imageUrlController = TextEditingController(text: p?.productImageStorageKey ?? "");
    _selectedCategoryId = p?.categoryId;
    _isAvailable = p?.isAvailable ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _sellingPriceController.dispose();
    _descController.dispose();
    _hsnController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  void _onBaseAmountChanged(String val) {
    if (_isSyncingPrice) return;
    _isSyncingPrice = true;
    final base = double.tryParse(val.trim()) ?? 0.0;
    final total = base * (1 + (_selectedTaxPercentage / 100.0));
    _sellingPriceController.text = base > 0 ? total.toStringAsFixed(2) : "";
    _isSyncingPrice = false;
    setState(() {});
  }

  void _onSellingPriceChanged(String val) {
    if (_isSyncingPrice) return;
    _isSyncingPrice = true;
    final total = double.tryParse(val.trim()) ?? 0.0;
    final divisor = 1 + (_selectedTaxPercentage / 100.0);
    final base = divisor > 0 ? (total / divisor) : total;
    _priceController.text = total > 0 ? base.toStringAsFixed(2) : "";
    _isSyncingPrice = false;
    setState(() {});
  }

  void _onTaxRateChanged(double newRate, int? taxId) {
    setState(() {
      _selectedTaxPercentage = newRate;
      _selectedTaxId = taxId;
    });
    final base = double.tryParse(_priceController.text.trim()) ?? 0.0;
    if (base > 0) {
      _isSyncingPrice = true;
      final total = base * (1 + (_selectedTaxPercentage / 100.0));
      _sellingPriceController.text = total.toStringAsFixed(2);
      _isSyncingPrice = false;
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategoryId == null || _selectedCategoryId == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please select a valid category.")),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final price = double.tryParse(_priceController.text.trim()) ?? 0.0;
    final tax = _selectedTaxPercentage;

    final categories = ref.read(categoriesProvider).asData?.value ?? [];
    final selectedCat = categories.cast<CategoryModel?>().firstWhere(
      (c) => c?.id == _selectedCategoryId,
      orElse: () => null,
    );

    final data = {
      "categoryId": _selectedCategoryId,
      "categoryName": selectedCat?.categoryName,
      "productName": _nameController.text.trim(),
      "description": _descController.text.trim().isEmpty ? null : _descController.text.trim(),
      "productImageStorageKey": _imageUrlController.text.trim().isEmpty ? null : _imageUrlController.text.trim(),
      "sellingPrice": price,
      if (_selectedTaxId != null) "taxId": _selectedTaxId,
      "taxPercentage": tax,
      "hsnCode": _hsnController.text.trim().isEmpty ? null : _hsnController.text.trim(),
      "isAvailable": _isAvailable,
    };

    bool success;
    if (widget.product == null) {
      success = await ref.read(productListNotifierProvider.notifier).createProduct(data);
    } else {
      success = await ref.read(productListNotifierProvider.notifier).updateProduct(widget.product!.id, data);
    }

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (success) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final isEditing = widget.product != null;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 550, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isEditing ? "Edit Product" : "Register New Product",
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  "One product has one single selling price without variants or add-ons.",
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const Divider(height: 24),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Category Dropdown
                        const Text("Category *", style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 6),
                        categoriesAsync.when(
                          loading: () => const LinearProgressIndicator(),
                          error: (_, __) => const Text("Failed to load categories"),
                          data: (categories) {
                            final exists = categories.any((c) => c.id == _selectedCategoryId);
                            final effectiveId = exists
                                ? _selectedCategoryId
                                : (categories.isNotEmpty ? categories.first.id : null);
                            if (_selectedCategoryId != effectiveId) {
                              _selectedCategoryId = effectiveId;
                            }

                            return DropdownButtonFormField<int>(
                              initialValue: effectiveId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                              items: categories.map((cat) {
                                return DropdownMenuItem<int>(
                                  value: cat.id,
                                  child: Text(cat.categoryName),
                                );
                              }).toList(),
                              onChanged: (val) {
                                setState(() {
                                  _selectedCategoryId = val;
                                });
                              },
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        // Product Name
                        AppTextField(
                          label: "Product Name *",
                          controller: _nameController,
                          hint: "e.g. Cappuccino, Veg Sandwich",
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return "Product name is required.";
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        // Base Amount, GST Tax Dropdown & Selling Price (Amount + Tax)
                        Builder(
                          builder: (context) {
                            final gstState = ref.watch(gstNotifierProvider);
                            final activeTaxes = gstState.taxes.where((t) => t.isActive).toList();

                            final ratesSeen = <double>{};
                            final dedupedOptions = <TaxModel>[];
                            for (final t in activeTaxes) {
                              if (ratesSeen.add(t.ratePercentage)) {
                                dedupedOptions.add(t);
                              }
                            }
                            if (dedupedOptions.isEmpty) {
                              dedupedOptions.add(TaxModel(
                                id: _selectedTaxId ?? 0,
                                taxName: _selectedTaxPercentage > 0
                                    ? "GST ${_selectedTaxPercentage.toStringAsFixed(1)}%"
                                    : "No Tax",
                                ratePercentage: _selectedTaxPercentage,
                                cgstPercentage: _selectedTaxPercentage / 2,
                                sgstPercentage: _selectedTaxPercentage / 2,
                                igstPercentage: _selectedTaxPercentage,
                                isActive: true,
                                isDefault: false,
                                isTaxInclusiveDefault: false,
                              ));
                            } else if (!ratesSeen.contains(_selectedTaxPercentage)) {
                              _selectedTaxPercentage = dedupedOptions.first.ratePercentage;
                              _selectedTaxId = dedupedOptions.first.id > 0 ? dedupedOptions.first.id : null;
                            }

                            final baseVal = double.tryParse(_priceController.text.trim()) ?? 0.0;
                            final taxAmt = baseVal * (_selectedTaxPercentage / 100.0);
                            final finalSelling = baseVal + taxAmt;

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: AppTextField(
                                        label: "Base Amount (₹) *",
                                        controller: _priceController,
                                        hint: "e.g. 25.00",
                                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                        onChanged: _onBaseAmountChanged,
                                        validator: (val) {
                                          if (val == null || val.trim().isEmpty) {
                                            return "Amount is required.";
                                          }
                                          final numVal = double.tryParse(val.trim());
                                          if (numVal == null || numVal <= 0) {
                                            return "Must be greater than 0.";
                                          }
                                          return null;
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      flex: 3,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text("GST Tax % *", style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                          const SizedBox(height: 6),
                                          DropdownButtonFormField<double>(
                                            initialValue: _selectedTaxPercentage,
                                            isExpanded: true,
                                            decoration: const InputDecoration(
                                              border: OutlineInputBorder(),
                                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                                            ),
                                            items: dedupedOptions.map((tax) {
                                              final rateStr = tax.ratePercentage == tax.ratePercentage.roundToDouble()
                                                  ? tax.ratePercentage.toInt().toString()
                                                  : tax.ratePercentage.toStringAsFixed(1);
                                              return DropdownMenuItem<double>(
                                                value: tax.ratePercentage,
                                                child: Text(
                                                  "${tax.taxName} ($rateStr%)",
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              );
                                            }).toList(),
                                            onChanged: (val) {
                                              if (val == null) return;
                                              final matched = dedupedOptions.firstWhere(
                                                (t) => t.ratePercentage == val,
                                                orElse: () => dedupedOptions.first,
                                              );
                                              _onTaxRateChanged(val, matched.id > 0 ? matched.id : null);
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                AppTextField(
                                  label: "Selling Price (Amount + Tax) (₹) *",
                                  controller: _sellingPriceController,
                                  hint: "Auto-calculated (or enter incl. tax)",
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  onChanged: _onSellingPriceChanged,
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
                                  ),
                                  child: Text(
                                    "Base: ₹${baseVal.toStringAsFixed(2)}  +  GST (${_selectedTaxPercentage.toStringAsFixed(1)}%): ₹${taxAmt.toStringAsFixed(2)}  =  Selling Price: ₹${finalSelling.toStringAsFixed(2)}",
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primaryDark),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        // HSN Code
                        AppTextField(
                          label: "HSN Code",
                          controller: _hsnController,
                          hint: "e.g. 0901, 1905",
                        ),
                        const SizedBox(height: 16),
                        // Product Image Upload
                        AppImageUploadPicker(
                          label: "Product Image",
                          hintText: "Upload image via Pozo API or edit URL",
                          initialImageUrl: _imageUrlController.text.trim().isNotEmpty
                              ? _imageUrlController.text.trim()
                              : null,
                          onImageUploaded: (url) {
                            setState(() {
                              _imageUrlController.text = url;
                            });
                          },
                          onImageRemoved: () {
                            setState(() {
                              _imageUrlController.clear();
                            });
                          },
                        ),
                        const SizedBox(height: 16),
                        // Description
                        AppTextField(
                          label: "Description",
                          controller: _descController,
                          hint: "Brief ingredients or serving description",
                          maxLines: 2,
                        ),
                        const SizedBox(height: 16),
                        // Availability Toggle
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text("Available for Billing", style: TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: const Text("If disabled, items cannot be ordered in POS billing.", style: TextStyle(fontSize: 12)),
                          value: _isAvailable,
                          activeColor: AppColors.primary,
                          onChanged: (val) => setState(() => _isAvailable = val),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text("Cancel"),
                    ),
                    const SizedBox(width: 12),
                    AppButton(
                      text: isEditing ? "Save Changes" : "Create Product",
                      isLoading: _isSubmitting,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
