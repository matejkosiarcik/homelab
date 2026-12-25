use proc_macro::TokenStream;
use quote::quote;
use syn::{ItemFn, parse_macro_input, parse_quote};

#[proc_macro_attribute]
pub fn entrypoint(attr: TokenStream, item: TokenStream) -> TokenStream {
    if !attr.is_empty() {
        return syn::Error::new(proc_macro2::Span::call_site(), "entrypoint does not accept arguments")
            .into_compile_error()
            .into();
    }
    let mut function = parse_macro_input!(item as ItemFn);
    if function.sig.ident != "main"
        || function.sig.asyncness.is_some()
        || !function.sig.inputs.is_empty()
        || !function.sig.generics.params.is_empty()
    {
        return syn::Error::new_spanned(
            &function.sig,
            "entrypoint requires a synchronous, zero-argument, non-generic main function",
        )
        .into_compile_error()
        .into();
    }
    function.sig.ident = parse_quote!(__entrypoint_run);
    quote! {
        #function

        fn main() {
            ::entrypoint_utils::logging::init();
            if let Err(err) = __entrypoint_run() {
                ::entrypoint_utils::prelude::Log.error(format_args!("{err:#}"));
                ::std::process::exit(1);
            }
        }
    }
    .into()
}
