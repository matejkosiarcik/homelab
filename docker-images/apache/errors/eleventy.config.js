import path from 'node:path';
import yaml from 'js-yaml';
import htmlmin from "html-minifier-terser";

export default function (eleventyConfig) {
    eleventyConfig.setInputDirectory('src');
    eleventyConfig.setOutputDirectory(path.join('dist', 'out'));
    eleventyConfig.addDataExtension('yml', (contents) => yaml.load(contents));

    // Minify HTML
    eleventyConfig.addTransform("htmlmin", function (content) {
        if ((this.page.outputPath || "").endsWith(".html")) {
            return htmlmin.minify(content, {
                useShortDoctype: true,
                removeComments: true,
                collapseWhitespace: true,
            });
        }

        return content;
    });
}

export const config = {
    markdownTemplateEngine: 'njk',
    htmlTemplateEngine: 'njk',
};
