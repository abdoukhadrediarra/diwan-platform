from django.urls import path

from apps.exports.api.views import poem_pdf
from .views import (CorpusView, DiwanBundleView, DiwanDetailView, DiwanListView, ImageSearchView, PoemDetailView,
                    SearchView, sitemap_xml)

urlpatterns = [
    path("corpus/", CorpusView.as_view(), name="api-corpus"),
    path("diwans/", DiwanListView.as_view(), name="api-diwans"),
    path("diwans/<slug:diwan>/", DiwanDetailView.as_view(), name="api-diwan"),
    path("diwans/<slug:diwan>/bundle/", DiwanBundleView.as_view(), name="api-diwan-bundle"),
    path("diwans/<slug:diwan>/poems/<slug:poem>/", PoemDetailView.as_view(), name="api-poem"),
    path("diwans/<slug:diwan>/poems/<slug:poem>/pdf/", poem_pdf, name="api-poem-pdf"),
    path("search/", SearchView.as_view(), name="api-search"),
    path("search/image/", ImageSearchView.as_view(), name="api-search-image"),
    path("sitemap.xml", sitemap_xml, name="api-sitemap"),
]
