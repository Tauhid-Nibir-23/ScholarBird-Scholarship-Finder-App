import 'package:flutter/material.dart';

import '../models/journey_post_model.dart';
import '../services/journey_posts_service.dart';

class JourneyPostsAdminPage extends StatelessWidget {
  const JourneyPostsAdminPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _editor(context),
          icon: const Icon(Icons.add),
          label: const Text('New post'),
        ),
        body: StreamBuilder<List<JourneyPost>>(
          stream: JourneyPostsService.instance.adminPosts(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('Could not load Journey posts.'));
            }
            if (!snapshot.hasData)
              return const Center(child: CircularProgressIndicator());
            final posts = snapshot.data!;
            if (posts.isEmpty)
              return const Center(child: Text('No Journey posts yet.'));
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: posts.length,
              itemBuilder: (context, index) {
                final post = posts[index];
                return Card(
                  child: ListTile(
                    title: Text(post.title),
                    subtitle: Text(post.body,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => _editor(context, post),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () async {
                        await JourneyPostsService.instance.delete(post.id);
                      },
                    ),
                  ),
                );
              },
            );
          },
        ),
      );

  Future<void> _editor(BuildContext context, [JourneyPost? post]) async {
    final title = TextEditingController(text: post?.title ?? '');
    final body = TextEditingController(text: post?.body ?? '');
    final coverUrl = TextEditingController(text: post?.coverImageUrl ?? '');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, MediaQuery.of(sheetContext).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(post == null ? 'New Journey Post' : 'Edit Journey Post',
              style: Theme.of(sheetContext).textTheme.titleLarge),
          TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Title')),
          TextField(
              controller: body,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(labelText: 'Story')),
          TextField(
              controller: coverUrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                  labelText: 'Supabase banner image public URL',
                  hintText: 'Paste the journey-covers public URL')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              try {
                await JourneyPostsService.instance.save(
                  id: post?.id,
                  title: title.text,
                  body: body.text,
                  coverImageUrl: coverUrl.text,
                );
                if (sheetContext.mounted) Navigator.pop(sheetContext);
              } catch (error) {
                if (sheetContext.mounted)
                  ScaffoldMessenger.of(sheetContext)
                      .showSnackBar(SnackBar(content: Text(error.toString())));
              }
            },
            child: const Text('Publish'),
          ),
        ]),
      ),
    );
    title.dispose();
    body.dispose();
    coverUrl.dispose();
  }
}
