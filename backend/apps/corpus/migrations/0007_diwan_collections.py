import django.db.models.deletion
from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ('corpus', '0006_quran'),
    ]

    operations = [
        migrations.AddField(model_name='diwan', name='collection', field=models.CharField(choices=[('2007', 'The 7 diwans (2007 edition: poems after the exile)'), ('ancient', 'Ancient diwans (Serigne Abdoul Ahad, 1970s: poems before and after the exile)'), ('books', 'Salawat and knowledge books')], default='2007', max_length=10)),
        migrations.AddField(model_name='diwan', name='kind', field=models.CharField(choices=[('poems', 'Diwan of poems'), ('book', 'Book (prose, salawat, knowledge)')], default='poems', max_length=10)),
        migrations.AddField(model_name='diwan', name='corpus_poems', field=models.PositiveIntegerField(default=0)),
        migrations.AddField(model_name='diwan', name='poems_after', field=models.PositiveIntegerField(default=0)),
        migrations.AddField(model_name='diwan', name='poems_before', field=models.PositiveIntegerField(default=0)),
        migrations.AddField(model_name='diwan', name='poems_before_new', field=models.PositiveIntegerField(default=0)),
        migrations.AddField(model_name='diwan', name='same_as', field=models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name='+', to='corpus.diwan')),
    ]
