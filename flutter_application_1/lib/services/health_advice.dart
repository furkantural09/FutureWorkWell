String getHealthAdvice(int todayCount, int totalCount) {
  if (todayCount == 0) {
    return "Bugün henüz egzersiz yapmadın. Boyun ağrısı riskin artabilir.";
  } else if (todayCount >= 1 && totalCount >= 5) {
    return "Harika gidiyorsun! Düzenli egzersiz boyun sağlığını korur 💪";
  } else {
    return "İyi bir başlangıç yaptın, devam et!";
  }
}
