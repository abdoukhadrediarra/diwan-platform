from django.conf import settings
from django.contrib import admin
from django.urls import include, path
from django.views.generic import TemplateView

from apps.corpus.api.views import ApiRootView, robots_txt

urlpatterns = [
    path("", ApiRootView.as_view(), name="api-root"),   # the server's home page: an index of the API
    path("robots.txt", robots_txt),
    path("admin/", admin.site.urls),
    path("api/v1/", include("apps.corpus.api.urls")),
]

if settings.DEBUG:
    # test page for search by photo: upload a photo, see each line outlined with the bayt found
    urlpatterns.append(path("dev/photo-search/",
                            TemplateView.as_view(template_name="corpus/photo_search_preview.html")))
