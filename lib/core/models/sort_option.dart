enum SortOption {
  dateNewToOld('Last modified: New → Old'),
  dateOldToNew('Last modified: Old → New'),
  nameAToZ('Name: A → Z'),
  nameZToA('Name: Z → A'),
  sizeSmallToLarge('File size: Small → Large'),
  sizeLargeToSmall('File size: Large → Small');

  final String label;
  const SortOption(this.label);
}
