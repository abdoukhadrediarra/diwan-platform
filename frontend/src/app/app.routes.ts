import { Routes } from '@angular/router';

export const routes: Routes = [
  {
    path: '',
    loadComponent: () => import('./features/home/home').then((m) => m.Home),
    title: "Addiwaan | L'œuvre de Cheikh Ahmadou Bamba",
  },
  {
    path: 'diwans',
    loadComponent: () => import('./features/diwans/diwan-list/diwan-list').then((m) => m.DiwanList),
    title: 'Les diwans | Addiwaan',
  },
  {
    path: 'diwans/:diwan',
    loadComponent: () => import('./features/diwans/diwan-detail/diwan-detail').then((m) => m.DiwanDetailPage),
  },
  {
    path: 'diwans/:diwan/:poem',
    loadComponent: () => import('./features/poem/poem-page/poem-page').then((m) => m.PoemPage),
  },
  {
    path: 'favoris',
    loadComponent: () => import('./features/favorites/favorites').then((m) => m.FavoritesPage),
    title: 'Mes favoris | Addiwaan',
  },
  {
    path: 'recherche',
    loadComponent: () => import('./features/search/search').then((m) => m.SearchPage),
    title: 'Recherche | Addiwaan',
  },
  {
    path: 'photo',
    loadComponent: () => import('./features/photo/photo').then((m) => m.PhotoPage),
    title: 'Recherche par photo | Addiwaan',
  },
  {
    path: '**',
    loadComponent: () => import('./shared/not-found/not-found').then((m) => m.NotFound),
    title: 'Page introuvable | Addiwaan',
  },
];
