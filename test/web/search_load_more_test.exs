defmodule Bonfire.Search.Web.SearchLoadMoreTest do
  @moduledoc """
  "Load more" on the search page goes on to the next page each time, and shows each result once, with an index that doesn't say which offset it answered for (as Sonic doesn't).

  The index adapter is a stub that serves the ids the test gives it, a page at a time.
  """
  use Bonfire.Search.ConnCase, async: false, needs_adapter: false
  @moduletag :ui

  alias Bonfire.Data.Identity.User
  alias Bonfire.Posts

  @posts "[id=the_search_results] .activity"
  @people "[id=the_search_results] .divide-divider > div"

  defmodule PagedAdapter do
    def search(_string, opts, _calculate_facets, _filter_facets) do
      hits =
        ProcessTree.get(:indexed_hits)
        |> Enum.slice(opts[:offset] || 0, opts[:limit])

      %{hits: hits, total: length(hits)}
    end
  end

  setup do
    Process.put([:bonfire_search, :adapter], PagedAdapter)
    assert Bonfire.Search.adapter() == PagedAdapter

    original_limit = Bonfire.Common.Config.get(:default_pagination_limit)
    Bonfire.Common.Config.put(:default_pagination_limit, 2)

    on_exit(fn ->
      Bonfire.Common.Config.put(:default_pagination_limit, original_limit)
    end)

    account = fake_account!()
    me = fake_user!(account)

    {:ok, conn: conn(user: me, account: account), me: me}
  end

  defp posts(user, count) do
    for i <- 1..count do
      {:ok, post} =
        Posts.publish(
          current_user: user,
          post_attrs: %{post_content: %{html_body: "crepuscular post number #{i}"}},
          boundary: "public"
        )

      %{"id" => post.id}
    end
  end

  defp search(conn, type) do
    conn
    |> visit("/search?facet[index_type]=#{type}&s=crepuscular")
    |> wait_async()
  end

  defp load_more(session) do
    session
    |> click_button("[data-id=load_more]", "Load more")
    |> wait_async()
  end

  test "each click shows the next page of posts, up to the last", %{conn: conn, me: me} do
    Process.put(:indexed_hits, posts(me, 5))

    conn
    |> search("Bonfire.Data.Social.Post")
    |> assert_has(@posts, count: 2)
    |> load_more()
    |> assert_has(@posts, count: 4)
    |> load_more()
    |> assert_has(@posts, count: 5)
    |> assert_has(@posts, text: "crepuscular post number 5", count: 1)
  end

  # a post indexed between two clicks moves the others along, so the next page can start with one already shown
  test "a post the next page repeats is shown once", %{conn: conn, me: me} do
    [first, second, third] = posts(me, 3)
    Process.put(:indexed_hits, [first, second, second, third])

    conn
    |> search("Bonfire.Data.Social.Post")
    |> assert_has(@posts, count: 2)
    |> load_more()
    |> assert_has(@posts, count: 3)
    |> assert_has(@posts, text: "crepuscular post number 3", count: 1)
  end

  test "a person the next page repeats is shown once", %{conn: conn} do
    [first, second, third] =
      for i <- 1..3,
          do: %{"id" => fake_user!("Crepuscular #{i}").id, "index_type" => "#{inspect(User)}"}

    Process.put(:indexed_hits, [first, second, second, third])

    conn
    |> search("Bonfire.Data.Identity.User")
    |> assert_has(@people, count: 2)
    |> load_more()
    |> assert_has(@people, count: 3)
  end
end
