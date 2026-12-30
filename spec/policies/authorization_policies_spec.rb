require "rails_helper"

RSpec.describe "current-role Pundit policies" do # rubocop:disable RSpec/DescribeClass -- cross-policy authorization matrix; multiple policy classes under test
  def user_with_role(name, email)
    User.create!(email: email, password: "password123").tap do |user|
      user.roles << Role.find_or_create_by!(name: name)
    end
  end

  let(:reader) { user_with_role("Reader", "policy-reader@example.com") }
  let(:reviewer) { user_with_role("Reviewer", "policy-reviewer@example.com") }
  let(:editor) { user_with_role("Editor", "policy-editor@example.com") }
  let(:admin) { user_with_role("Admin", "policy-admin@example.com") }

  it "keeps catalogue writes unavailable to readers and available to wine managers" do
    category = Category.new(name: "Policy category")

    expect(CategoryPolicy.new(reader, category)).not_to be_create
    expect(CategoryPolicy.new(reviewer, category)).to be_create
    expect(CategoryPolicy.new(editor, category)).to be_create
    expect(CategoryPolicy.new(admin, category)).to be_create
  end

  it "keeps destructive wine actions restricted to catalogue managers" do
    wine = Wine.new(name: "Policy wine")

    expect(WinePolicy.new(reviewer, wine)).not_to be_destroy
    expect(WinePolicy.new(editor, wine)).to be_destroy
    expect(WinePolicy.new(admin, wine)).to be_destroy
  end

  it "scopes wine packages to managers, reviewers, and recorders" do
    producer = Producer.create!(name: "Policy producer")
    own = WinePackage.create!(producer: producer, reviewer: reviewer, created_by: admin)
    recorded = WinePackage.create!(producer: producer, reviewer: reader, created_by: reviewer)
    other = WinePackage.create!(producer: producer, reviewer: reader, created_by: reader)

    reviewer_ids = WinePackagePolicy::Scope.new(reviewer, WinePackage.all).resolve.pluck(:id)
    expect(reviewer_ids).to contain_exactly(own.id, recorded.id)
    expect(WinePackagePolicy::Scope.new(editor, WinePackage.all).resolve).to include(own, recorded, other)
  end

  it "keeps article projects private to their creator unless the user is a catalogue manager" do
    own = ArticleProject.create!(name: "Own project", created_by: reviewer)
    other = ArticleProject.create!(name: "Other project", created_by: reader)

    expect(ArticleProjectPolicy.new(reviewer, own)).to be_update
    expect(ArticleProjectPolicy.new(reviewer, other)).not_to be_update
    expect(ArticleProjectPolicy.new(editor, other)).to be_update
  end

  it "uses the real admin role for administrative policy decisions" do
    expect(AdministrationPolicy.new(reader, :administration)).not_to be_access
    expect(AdministrationPolicy.new(admin, :administration)).to be_access
  end
end
